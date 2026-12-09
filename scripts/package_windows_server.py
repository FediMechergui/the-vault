"""Build the offline Windows x64 server from a Git checkout on Windows or Linux.

Use Python 3.11 with grpcio-tools==1.62.3 and uv on PATH. Run:
    python scripts/package_windows_server.py
Pass --cache DIR to reuse checked upstream downloads between builds.
"""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
from urllib.request import urlopen
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from vault_core.face_models import MODELS

VERSION = "0.2.1"
PYTHON_ARCHIVE = "cpython-3.11.18+20261110-x86_64-pc-windows-msvc-install_only_stripped.tar.gz"
PYTHON_URL = f"https://github.com/astral-sh/python-build-standalone/releases/download/20261110/{PYTHON_ARCHIVE}"
PYTHON_SHA = "f31751f4a8483f5ac7cd77ad83f8dfb80d9f2a7245bff1585e27516c777fb46f"
CRT_SHA = "cc0ff0eb1dc3f5188ae6300faef32bf5beeba4bdd6e8e445a9184072096b713b"
CRT_URL = ("https://download.visualstudio.microsoft.com/download/pr/3d45ef10-4d79-4d96-ba6f-3b0615ee9602/"
           + CRT_SHA.upper() + "/VC_redist.x64.exe")
LOCK = ROOT / "scripts/windows-server-requirements.lock"


def checked_asset(path, url, digest):
    def matches(candidate):
        if not candidate.is_file():
            return False
        with candidate.open("rb") as src:
            return hashlib.file_digest(src, "sha256").hexdigest() == digest

    if matches(path):
        return path
    print(f"Downloading {path.name}", flush=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
    try:
        with urlopen(url, timeout=120) as response, temporary.open("wb") as output:
            shutil.copyfileobj(response, output)
        if not matches(temporary):
            raise ValueError(f"Unexpected SHA-256 for {path.name}")
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)
    return path


def copy_server(stage, cache):
    folders = ("assets/", "contracts/", "docs/", "gateway/", "matlab-engine/", "scripts/",
               "tests/", "vault_core/", "vision-py/")
    root_files = {"README.md", "TESTING.md", "pyproject.toml", "requirements.txt", "Start THE VAULT.cmd",
                  "The_Vaulte_Cahier_des_charges.pdf", "specification-extracted.txt", ".dockerignore",
                  "docker-compose.yml", "compose.matlab-dev.yml", "compose.matlab-network.yml",
                  "compose.matlab.yml", "infra/minio.Dockerfile", "infra/certs/.gitkeep"}
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0")
    for name in tracked:
        if name not in root_files and not name.startswith(folders):
            continue
        target = stage / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, target)
    for filename, model in MODELS.items():
        source = checked_asset(cache / filename, model["source"], model["sha256"])
        shutil.copyfile(source, stage / "vision-py/models" / filename)
    shutil.copyfile(ROOT / "scripts/windows-server/START HERE.txt", stage / "START HERE.txt")
    for launcher in ("Start THE VAULT.cmd", "START HERE.txt"):
        path = stage / launcher
        path.write_bytes(path.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"))
    subprocess.run([sys.executable, "-m", "grpc_tools.protoc", "-I.", f"--python_out={stage}",
                    f"--grpc_python_out={stage}", "contracts/vision.proto"], cwd=ROOT, check=True)


def install_runtime(stage, cache):
    runtime = stage / "runtime"
    source = checked_asset(cache / PYTHON_ARCHIVE, PYTHON_URL, PYTHON_SHA)
    with tarfile.open(source, "r:gz") as tar:
        for member in tar:
            if not member.isfile():
                continue
            rel = Path(member.name).relative_to("python")
            if rel.is_absolute() or ".." in rel.parts:
                raise ValueError("Unexpected archive path")
            target = runtime / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            with tar.extractfile(member) as src, target.open("wb") as dest:
                shutil.copyfileobj(src, dest)
    packages = stage.parent / "windows-wheels"
    subprocess.run(["uv", "pip", "install", "--python", sys.executable, "--python-version", "3.11",
                    "--python-platform", "x86_64-pc-windows-msvc", "--only-binary", ":all:",
                    "--target", str(packages), "--require-hashes", "--no-deps", "-r", str(LOCK)], check=True)
    # uv writes host-specific CLI wrappers; the Windows launcher uses python -m.
    shutil.copytree(packages, runtime / "Lib/site-packages", dirs_exist_ok=True,
                    ignore=lambda src, names: set(names) & {"bin", "Scripts", ".lock"}
                    if Path(src) == packages else set())
    vendor = stage / "prerequisites"
    vendor.mkdir()
    shutil.copyfile(checked_asset(cache / "VC_redist.x64.exe", CRT_URL, CRT_SHA), vendor / "VC_redist.x64.exe")
    shutil.copyfile(ROOT / "scripts/windows-server/SOURCES.txt", vendor / "SOURCES.txt")
    shutil.copyfile(LOCK, vendor / "PYTHON-PACKAGES.txt")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / f"dist/the-vault-server-v{VERSION}-windows-x64.zip")
    parser.add_argument("--cache", type=Path, default=ROOT / ".local/windows-build-cache")
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.output.parent) as tmp:
        stage = Path(tmp) / "server"
        stage.mkdir()
        copy_server(stage, args.cache)
        install_runtime(stage, args.cache)
        built = Path(tmp) / "bundle.zip"
        with ZipFile(built, "w") as archive:
            for path in sorted(stage.rglob("*")):
                if not path.is_file() or "__pycache__" in path.parts or path.suffix == ".pyc":
                    continue
                info = ZipInfo(path.relative_to(stage).as_posix())  # Stable timestamp.
                info.compress_type = ZIP_DEFLATED
                info.create_system = 0  # Windows ZIP.
                info.external_attr = 0x20
                with path.open("rb") as src, archive.open(info, "w") as target:
                    shutil.copyfileobj(src, target)
        built.replace(args.output)
    with args.output.open("rb") as final:
        print(f"{hashlib.file_digest(final, 'sha256').hexdigest()}  {args.output.name}")


if __name__ == "__main__":
    main()
