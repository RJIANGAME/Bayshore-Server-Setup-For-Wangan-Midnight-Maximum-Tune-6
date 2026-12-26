"""Build an additive 1.8.1 server revision and a two-file repair for interrupted setups."""
from pathlib import Path
from zipfile import ZipFile
import hashlib

from build_setup_packages import fix_server_dependencies, write_zip


def main():
    releases = Path(__file__).resolve().parents[1] / "releases"
    original = releases / "Bayshore-WMMT6-Server-Setup-v1.8.1.zip"
    if hashlib.sha256(original.read_bytes()).hexdigest() != "84639a991b393222b453cc47c795850d056c808bfcd9caa93b380c9f335f32f1":
        raise ValueError("Expected the original 1.8.1 server archive.")
    with ZipFile(original) as source:
        entries = {name: source.read(name) for name in source.namelist()}
    before = entries.copy()
    fix_server_dependencies(entries)
    changed = {name: data for name, data in entries.items() if before[name] != data}
    if set(changed) != {"server/package.json", "server/package-lock.json"}:
        raise ValueError("Expected exactly the two npm manifests to change.")
    records = []
    for role, files in (("Setup", entries), ("npm-Repair", changed)):
        path = releases / f"Bayshore-WMMT6-Server-{role}-v1.8.1-r1.zip"
        records.append(f"{write_zip(path, files)}  {path.name}")
    (releases / "SHA256SUMS-Server-v1.8.1-r1.txt").write_text("\n".join(records)+"\n", encoding="ascii")


if __name__ == "__main__":
    main()
