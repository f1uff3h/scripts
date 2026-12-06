import hashlib
import io
import json
import os
from pathlib import Path
import socket
import subprocess
import tarfile
import tempfile
import unittest


REPOSITORY = Path(__file__).resolve().parents[1]
DISPATCHER = r"""#!/usr/bin/python3
import hashlib
import json
import os
from pathlib import Path
import shutil
import sys

root = Path(os.environ["INSTALLER_TEST_ROOT"])
name, args = Path(sys.argv[0]).name, sys.argv[1:]
body = sys.stdin.read() if name == "sudo" else ""
with (root / "commands.jsonl").open("a") as log:
    log.write(json.dumps([name, args, body]) + "\n")

def fail(message, status=1):
    print(message, file=sys.stderr)
    sys.exit(status)

def safe(path):
    path = Path(path).absolute()
    if path == root or not path.is_relative_to(root):
        fail(f"Refusing a test write outside its workspace: {path}")
    return path

if name == "id":
    print("testuser")
elif name == "getent":
    print(f"testuser:x:1000:1000::{root}/home/testuser:/bin/bash")
elif name == "uname":
    print(os.environ.get("TEST_ARCH", "x86_64"))
elif name == "systemctl":
    if args[0] in ("is-enabled", "is-active"):
        enabled = (args[-1].endswith(".timer") and os.environ.get("TEST_TIMER") == "1"
                   or args[-1].endswith(".service") and os.environ.get("TEST_UPDATER_SERVICE") == "1")
        sys.exit(0 if enabled else 1)
elif name == "rm":
    for arg in args:
        if not arg.startswith("-"):
            path = safe(arg)
            shutil.rmtree(path) if path.is_dir() else path.unlink(missing_ok=True)
elif name == "go":
    if args[0] == "version":
        print(f"go version {Path(sys.argv[0]).resolve().parents[1].name} linux/amd64")
    elif args[0] == "install":
        binary = args[1].split("@")[0].split("/")[-1]
        destination = safe(Path(os.environ["GOBIN"]) / binary)
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text("test Go tool\n")
elif name == "curl":
    url = next(arg for arg in args if arg.startswith("https://"))
    if os.environ.get("TEST_DOWNLOAD_FAILURE") == "1":
        fail("mock download failed", 22)
    fixtures = root / "fixtures"
    checksum_target = os.environ.get("TEST_BAD_CHECKSUM")
    if "handlers.sh" in url:
        data = b'log() { printf "%s: %s\\n" "$1" "$2"; }; handle_root() { :; }; handle_errors() { :; }\n'
    elif url == "https://go.dev/VERSION?m=text":
        data = b"go1.25.1\ntime 2025-09-03T14:31:50Z\n"
    elif url.startswith("https://dl.google.com/go/") and url.endswith(".tar.gz.sha256"):
        archive = fixtures / url.rsplit("/", 1)[1].removesuffix(".sha256")
        if not archive.is_file():
            fail("curl: (22) The requested URL returned error: 404", 22)
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        data = ("0" * 64 if checksum_target == "go" else digest).encode()
    elif url.endswith("stable.txt"):
        data = b"v1.34.0\n"
    elif "api.github.com" in url:
        data = b'{"tag_name": "v4.0.0"}'
    elif url.endswith("kubectl.sha256"):
        data = ("0" * 64 if checksum_target == "kubectl" else hashlib.sha256(b"test kubectl\n").hexdigest()).encode()
    elif url.endswith("/kubectl"):
        data = b"test kubectl\n"
    elif url.endswith(".sha256sum"):
        archive = url.rsplit("/", 1)[1].removesuffix(".sha256sum")
        digest = hashlib.sha256((fixtures / archive).read_bytes()).hexdigest()
        data = f'{"0" * 64 if checksum_target == "helm" else digest}  {archive}\n'.encode()
    else:
        archive = fixtures / url.rsplit("/", 1)[1]
        if not archive.is_file():
            fail(f"Unexpected download: {url}")
        data = archive.read_bytes()
    if "-o" in args:
        safe(args[args.index("-o") + 1]).write_bytes(data)
    else:
        sys.stdout.buffer.write(data)
elif name not in ("sudo", "dnf", "apt-get", "tic", "infocmp", "cp",
                  "desktop-file-install", "update-desktop-database", "make"):
    fail(f"Unexpected mock command: {name}")
"""

EXTRA_FLATPAKS = {
    "com.github.xournalpp.xournalpp", "com.protonvpn.www",
    "com.remnantsoftheprecursors.ROTP", "garden.jamie.Morphosis",
    "im.riot.Riot", "io.freetubeapp.FreeTube", "md.obsidian.Obsidian",
    "me.iepure.devtoolbox", "no.bragefuglseth.Keypunch",
    "org.deluge_torrent.deluge", "org.gaphor.Gaphor", "org.gimp.GIMP",
    "org.qbittorrent.qBittorrent", "org.videolan.VLC",
}
ORIGINAL_FLATPAKS = {
    "com.github.tchx84.Flatseal", "ca.desrt.dconf-editor",
    "com.bitwarden.desktop", "com.brave.Browser", "com.jgraph.drawio.desktop",
    "com.mattjakeman.ExtensionManager", "com.rustdesk.RustDesk",
    "me.proton.Mail", "org.localsend.localsend_app",
}


class InstallerTests(unittest.TestCase):
    def archive(self, path, files):
        with tarfile.open(path, "w:gz") as archive:
            for name, content in files.items():
                data = content.encode()
                entry = tarfile.TarInfo(name)
                entry.size = len(data)
                entry.mode = 0o755
                archive.addfile(entry, io.BytesIO(data))

    def workspace(self):
        temporary = tempfile.TemporaryDirectory(prefix="installer-tests-")
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        for directory in ("mocks", "fixtures", "tmp", "home/testuser/bin/neovim",
                          "usr/local/bin", "usr/local/go", "var/lib/docker"):
            (root / directory).mkdir(parents=True)
        (root / "var/lib/docker/keep").write_text("existing Docker data")
        (root / "usr/local/go/keep").write_text("existing Go SDK")
        dispatcher = root / "mocks/dispatch"
        dispatcher.write_text(DISPATCHER)
        dispatcher.chmod(0o755)
        for command in ("curl", "id", "getent", "uname", "sudo", "dnf",
                        "apt-get", "systemctl", "rm", "tic", "infocmp", "cp",
                        "desktop-file-install", "update-desktop-database", "make"):
            (root / "mocks" / command).symlink_to(dispatcher)
        for version in ("go1.25.1", "go1.23.6"):
            for arch in ("amd64", "arm64"):
                self.archive(root / "fixtures" / f"{version}.linux-{arch}.tar.gz",
                             {"go/bin/go": DISPATCHER, "go/bin/gofmt": "test gofmt\n"})
        for arch in ("amd64", "arm64"):
            self.archive(root / "fixtures" / f"helm-v4.0.0-linux-{arch}.tar.gz",
                         {f"linux-{arch}/helm": "test helm\n"})
        return root

    def run_installer(self, script="dev-workstation-config.sh", os_id="fedora",
                      root=None, **settings):
        root = root or self.workspace()
        (root / "os-release").write_text(f"ID={os_id}\n")
        (root / "commands.jsonl").write_text("")
        source = (REPOSITORY / script).read_text()
        source = source.replace("/etc/os-release", str(root / "os-release"))
        source = source.replace("/usr/local", str(root / "usr/local"))
        source = source.replace("/run/user", str(root / "run/user"))
        executable = root / script
        executable.write_text(source)
        environment = os.environ.copy()
        for name in ("GO_VERSION", "KUBECTL_VERSION", "HELM_VERSION",
                     "TEST_ARCH", "TEST_TIMER", "TEST_BAD_CHECKSUM",
                     "TEST_DOWNLOAD_FAILURE", "TEST_UPDATER_SERVICE"):
            environment.pop(name, None)
        environment.update(settings)
        environment.update(INSTALLER_TEST_ROOT=str(root), TMPDIR=str(root / "tmp"),
                           PATH=f"{root}/mocks:/usr/bin:/bin", BASH_ENV="/dev/null")
        result = subprocess.run(
            ["/bin/bash", str(executable)], env=environment,
            capture_output=True, text=True, timeout=30,
        )
        calls = [json.loads(line) for line in (root / "commands.jsonl").read_text().splitlines()]
        for name, _, body in calls:
            if name == "sudo" and body:
                syntax = subprocess.run(
                    ["/bin/bash", "-n"], input=body, capture_output=True, text=True,
                )
                self.assertEqual(syntax.returncode, 0, syntax.stderr)
        self.assertEqual((root / "var/lib/docker/keep").read_text(), "existing Docker data")
        self.assertEqual((root / "usr/local/go/keep").read_text(), "existing Go SDK")
        return result, calls, root

    def test_fedora_latest_and_rerun(self):
        result, calls, root = self.run_installer()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        packages = next(args for name, args, _ in calls if name == "dnf")
        self.assertTrue({"podman", "podman-compose", "syncthing", "clamav", "clamav-freshclam"} <= set(packages))
        cargo = next(args for name, args, _ in calls if name == "sudo" and "install" in args)
        self.assertTrue({"bat", "just", "lsd", "mcfly"} <= set(cargo))
        self.assertNotIn("nu", cargo)
        self.assertEqual((root / "usr/local/bin/go").resolve(), root / "usr/local/lib/go/go1.25.1/bin/go")
        for binary in ("lazygit", "fzf", "cobra-cli", "kubectl", "helm"):
            self.assertTrue((root / "usr/local/bin" / binary).is_file(), binary)
        bodies = "\n".join(body for name, _, body in calls if name == "sudo")
        self.assertIn("--no-modify-path", bodies)
        self.assertNotIn(".config/", bodies)
        self.assertNotIn("override set", bodies)
        self.assertFalse(any("docker" in arg for _, args, _ in calls for arg in args))
        result, calls, _ = self.run_installer(root=root)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(any(name == "curl" and any(arg.endswith("/go1.25.1.linux-amd64.tar.gz") for arg in args) for name, args, _ in calls))

    def test_ubuntu_pinned_arm64(self):
        result, calls, root = self.run_installer(
            os_id="ubuntu", GO_VERSION="go1.23.6", TEST_ARCH="aarch64",
            KUBECTL_VERSION="v1.34.0", HELM_VERSION="v4.0.0",
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        apt = [args for name, args, _ in calls if name == "apt-get"]
        self.assertEqual(apt[0], ["update"])
        self.assertFalse(any("remove" in args for args in apt))
        self.assertTrue({"podman", "syncthing", "clamav", "clamav-freshclam"} <= set(apt[1]))
        self.assertTrue((root / "usr/local/lib/go/go1.23.6/bin/go").exists())
        urls = [arg for name, args, _ in calls if name == "curl" for arg in args if arg.startswith("https:")]
        self.assertIn("https://dl.google.com/go/go1.23.6.linux-arm64.tar.gz.sha256", urls)
        self.assertNotIn("https://go.dev/VERSION?m=text", urls)
        self.assertTrue(any("linux-arm64" in url for url in urls))
        self.assertFalse(any("stable.txt" in url or "api.github.com" in url for url in urls))

    def test_preserves_fedora_updater_timer(self):
        result, calls, _ = self.run_installer(TEST_TIMER="1")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        enabled = [args for name, args, _ in calls if name == "systemctl" and args[0] == "enable"]
        self.assertEqual(enabled, [["enable", "--now", "clamav-freshclam-once.timer"]])

    def test_conflicting_updaters_stop_before_starting_another(self):
        result, calls, _ = self.run_installer(TEST_TIMER="1", TEST_UPDATER_SERVICE="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Both FreshClam updater mechanisms", result.stdout)
        self.assertFalse(any(name == "systemctl" and args[0] == "enable" for name, args, _ in calls))

    def test_gnome_extensions_install_through_session_bus(self):
        root = self.workspace()
        home = root / "home/testuser"
        (home / ".config").mkdir()
        (home / ".config/gnome-extensions.txt").write_text(
            "# comment\nnew@example.com\n\nold@example.com\n../../bad\n")
        (home / ".local/share/gnome-shell/extensions/old@example.com").mkdir(parents=True)

        result, calls, _ = self.run_installer(root=root)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("No session bus", result.stdout)
        self.assertFalse(any(name == "sudo" and "gdbus" in args for name, args, _ in calls))

        bus = root / "run/user/1000/bus"
        bus.parent.mkdir(parents=True)
        server = socket.socket(socket.AF_UNIX)
        self.addCleanup(server.close)
        server.bind(str(bus))
        result, calls, _ = self.run_installer(root=root)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        installs = [args for name, args, _ in calls if name == "sudo" and "gdbus" in args]
        self.assertEqual([args[-1] for args in installs], ["new@example.com"])
        self.assertIn(f"DBUS_SESSION_BUS_ADDRESS=unix:path={bus}", installs[0])
        self.assertIn("Invalid extension UUID: ../../bad", result.stdout)

    def test_invalid_or_unavailable_go(self):
        for version in ("../../bad", "1.99.0"):
            with self.subTest(version=version):
                result, calls, root = self.run_installer(GO_VERSION=version)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse((root / "usr/local/bin/go").exists())
                self.assertNotIn("configured successfully", result.stdout)
                if version == "../../bad":
                    self.assertFalse(any(name in ("dnf", "apt-get") for name, _, _ in calls))
                else:
                    self.assertIn("No Go release found", result.stdout)

    def test_checksum_failures_stop_installation(self):
        for tool in ("go", "kubectl", "helm"):
            with self.subTest(tool=tool):
                result, _, root = self.run_installer(TEST_BAD_CHECKSUM=tool)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("FAILED", result.stdout)
                self.assertFalse((root / "usr/local/bin" / tool).exists())
                self.assertEqual(list((root / "tmp").iterdir()), [])
                self.assertNotIn("configured successfully", result.stdout)

    def test_flatpaks_preserve_originals_and_add_exactly_fourteen(self):
        for os_id, package_manager in (("fedora", "dnf"), ("ubuntu", "apt-get")):
            with self.subTest(os=os_id):
                result, calls, _ = self.run_installer("flatpak.sh", os_id=os_id)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertTrue(any(name == package_manager and "flatpak" in args for name, args, _ in calls))
                install = next(args for name, args, _ in calls if name == "sudo" and "install" in args)
                applications = install[install.index("flathub") + 1:]
                self.assertEqual(set(applications), ORIGINAL_FLATPAKS | EXTRA_FLATPAKS)
                self.assertEqual(len(applications), 23)
                self.assertIn("--user", install)
                self.assertIn("-H", install)

    def test_unsupported_platforms_do_not_provision(self):
        for script in ("dev-workstation-config.sh", "flatpak.sh"):
            with self.subTest(script=script):
                result, calls, _ = self.run_installer(script, os_id="unsupported")
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(any(name in ("sudo", "dnf", "apt-get", "systemctl") for name, _, _ in calls))
        result, calls, _ = self.run_installer(TEST_ARCH="riscv64")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(any(name in ("sudo", "dnf", "apt-get") for name, _, _ in calls))

    def test_download_errors_are_fatal(self):
        for script in ("dev-workstation-config.sh", "flatpak.sh"):
            with self.subTest(script=script):
                result, calls, _ = self.run_installer(script, TEST_DOWNLOAD_FAILURE="1")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("mock download failed", result.stderr)
                self.assertEqual([name for name, _, _ in calls], ["curl"])


if __name__ == "__main__":
    unittest.main()
