"""Build setup ZIPs from explicit sources; never include a running server's saves/secrets."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

ASSETS = {
    'bngrw.dll': 'D5810791A14D3DA64EBCC186D81DE7574FDBF67E89EBBFE225F65D941507627B',
    'setting.lua.gz': '298852A70485DBBAA889739A8A360923DFE7262231AE15CCE758F56ABF8093DD',
    'server_wangan.crt': 'D3A67BD19DCE52D8062EA5D83A555311B25DD675010B6E7B49D60FA42AB6E377',
    'server_wangan.key': '56ABEB63F00A04D54D709253E5F0F13B35ED72D4C41262A0A40F8D8BEF557C2B',
}
APP_FILES = (
    'package.json', 'package-lock.json', 'tsconfig.json', 'tsconfig.proto.json',
    '.env.example', 'config.example.json', 'LICENSE',
    'scripts/Setup.ps1', 'scripts/Start.ps1', 'scripts/Stop.ps1',
    'scripts/Configure-Firewall.ps1', 'scripts/HealthCheck.ps1', 'scripts/Start-MaxiTerminal.ps1',
)


def fix_server_dependencies(entries):
    """Correct the 1.8.1 lockfile only. Keep newer upstream dependency trees intact."""
    key = '@opentelemetry/api'
    manifest = json.loads(entries['server/package.json'])
    lock = json.loads(entries['server/package-lock.json'])
    packages = lock['packages']
    api = packages.get('node_modules/' + key, {})
    if api.get('version') != '1.3.0':
        return
    if (manifest['dependencies'].get(key) != '^1.3.0' or
            packages['']['dependencies'].get(key) != '^1.3.0' or
            packages.get('node_modules/@opentelemetry/auto-instrumentations-node', {}).get('version') != '0.50.2'):
        raise ValueError('Unrecognized OpenTelemetry 1.3.0 tree. Resolve peer dependencies before packaging.')
    # 1.9.0 satisfies both >=1.7 and <1.10 peer requirements in this tree.
    manifest['dependencies'][key] = packages['']['dependencies'][key] = '1.9.0'
    api.update(version='1.9.0', resolved='https://registry.npmjs.org/@opentelemetry/api/-/api-1.9.0.tgz',
               integrity='sha512-3giAOQvZiH5F9bMlMiv8+GSPMeqg0dbaeo58/0SlA9sxSqZhnUtxzX9/2FzyhS9sWQf5S0GJE0AKBrFqjpeYcg==')
    for name in ('prisma', '@prisma/engines'):
        entry = packages['node_modules/' + name]
        if entry.get('version') == '4.16.0' and entry.get('dev'):
            packages['node_modules/' + name] = {
                ('devOptional' if k == 'dev' else k): v for k, v in entry.items()
            }
    for path, obj in [('server/package.json', manifest), ('server/package-lock.json', lock)]:
        newline = '\r\n' if b'\r\n' in entries[path] else '\n'
        text = json.dumps(obj, ensure_ascii=False, indent=2) + '\n'
        entries[path] = text.replace('\n', newline).encode('utf-8')


def source_files(root, folder):
    for path in sorted((root / folder).rglob('*')):
        if path.is_symlink():
            continue
        if not path.is_file():
            continue
        relative = path.relative_to(root)
        if any(p in {'backups', '__pycache__', '.git'} for p in relative.parts):
            continue
        if path.suffix in {'.log', '.pid', '.bak', '.pyc'}:
            continue
        if path.suffix.lower() not in {'.ps1', '.bat', '.md', '.py', '.pyw', '.patch', '.txt', '.ts', '.js', '.sql', '.prisma', '.toml'} and relative.as_posix() != 'client-setup/client-config.json':
            continue
        if relative.as_posix() == 'client-setup/client-config.json':
            # Never bundle a workstation's customized paths or network settings.
            yield relative.as_posix(), (Path(__file__).parent / 'client-defaults.json').read_bytes()
            continue
        yield relative.as_posix(), path.read_bytes()


def write_zip(path, entries):
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as output:
        for name, content in sorted(entries.items()):
            if name.endswith('.bat'):
                content = content.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
            info = zipfile.ZipInfo(name, (2026, 10, 4, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            output.writestr(info, content)
    with zipfile.ZipFile(path) as check:
        if check.testzip():
            raise ValueError(f'Corrupt archive: {path}')
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--bayshore-root', type=Path, required=True)
    parser.add_argument('--setup-root', type=Path, required=True)
    parser.add_argument('--asset-zip', type=Path, required=True)
    parser.add_argument('--tap-dir', type=Path, help='Folder with the built BayshoreTap.exe and BayshoreTap.apk')
    parser.add_argument('--runtime-zip', type=Path, required=True)
    parser.add_argument('--client-only', action='store_true')
    parser.add_argument('--version', default='1.8.9-dev')
    args = parser.parse_args()
    assets = {}
    with zipfile.ZipFile(args.asset_zip) as previous:
        for name, expected in ASSETS.items():
            if name == 'bngrw.dll':
                # Older setup ZIPs contain the superseded reader.
                data = (args.setup_root / 'client-setup/assets/bngrw.dll').read_bytes()
            else:
                entry = next(p for p in previous.namelist() if p.replace('\\', '/').endswith('/assets/' + name))
                data = previous.read(entry)
            if hashlib.sha256(data).hexdigest().upper() != expected:
                raise ValueError(f'Asset hash mismatch: {name}')
            assets[name] = data
    runtime = args.runtime_zip.read_bytes()
    if hashlib.sha256(runtime).hexdigest() != '7da6b385b670734447fc1a56a13fb28361d517b0a4d7a56b24b2ec5c156ae5c0':
        raise ValueError('Unexpected OpenParrot archive')
    assets['OpenParrotx64.zip'] = runtime
    client = dict(source_files(args.setup_root, 'client-setup'))
    for name in ('scripts/Keyboard.xml', 'scripts/WMMT6-LAN-Template.xml', 'third-party/BanaTap-source.zip', 'third-party/BanaTap-LICENSE.txt'):
        key = 'client-setup/' + name
        client[key] = (args.setup_root / key).read_bytes()
    if hashlib.sha256(client['client-setup/third-party/BanaTap-source.zip']).hexdigest() != '61a4c56b81f171693294c4ad631e95a88a31d18ce9837f9262444bcfffb03ee1':
        raise ValueError('Unexpected BanaTap source archive')
    if args.tap_dir:
        for filename in ('BayshoreTap.exe', 'BayshoreTap.apk'):
            client['client-setup/BayshoreTap/' + filename] = (args.tap_dir / filename).read_bytes()
        client['client-setup/BayshoreTap/README.md'] = (args.setup_root / 'phone-reader/README.md').read_bytes()
    client['client-setup/scripts/garage3d.py'] = (args.setup_root / 'database-editor/garage3d.py').read_bytes()
    client['QUICK-START.md'] = (args.setup_root / 'QUICK-START.md').read_bytes()
    client['START-PLAYER.bat'] = (args.setup_root / 'START-PLAYER.bat').read_bytes()
    client['client-setup/scripts/Test-Multiplayer-Network.ps1'] = (args.setup_root / 'server-terminal-setup/scripts/Test-Multiplayer-Network.ps1').read_bytes()
    for name, data in assets.items():
        client['client-setup/assets/' + name] = data
    if hashlib.sha256(client['client-setup/scripts/WMMT6-LAN-Template.xml']).hexdigest() != '98e820e653cd3827cf929f6d94ac96ec1a815c30d1522b58c1bdfacaec8c9023':
        raise ValueError('Unexpected LAN template')
    if args.client_only:
        dest = args.setup_root / 'releases' / f'Bayshore-WMMT6-Client-Setup-v{args.version}.zip'
        dest.parent.mkdir(exist_ok=True)
        digest = write_zip(dest, client)
        dest.with_suffix('.sha256').write_text(f'{digest}  {dest.name}\n', encoding='ascii')
        print(dest, digest)
        return
    server = {'START-SERVER.bat': (args.setup_root / 'START-SERVER.bat').read_bytes()}
    server['database-editor/garage3d.html'] = (args.setup_root / 'database-editor/garage3d.html').read_bytes()
    server['database-editor/garage.png'] = (args.setup_root / 'database-editor/garage.png').read_bytes()
    server['database-editor/Export-Tap-Players.pyw'] = (args.setup_root / 'phone-reader/Export-Tap-Players.pyw').read_bytes()
    for folder in ('server-terminal-setup', 'server-setup', 'server-tools', 'database-editor'):
        server.update(source_files(args.setup_root, folder))
    for name in ('SERVER-MENU.bat', 'Configure-Server.bat', 'Backup-Player-Data.bat', 'Restore-Player-Data.bat', 'Merge-Player-Data.bat', 'Bayshore-Database-Editor.bat', 'QUICK-START.md'):
        server[name] = (args.setup_root / name).read_bytes()
    for name in APP_FILES:
        server['server/' + name] = (args.bayshore_root / name).read_bytes()
    for script in ('Postgres.ps1', 'Setup.ps1', 'Start.ps1', 'HealthCheck.ps1', 'Stop.ps1', 'Process.ps1'):
        server['server/scripts/' + script] = (args.setup_root / 'scripts/server' / script).read_bytes()
    fix_server_dependencies(server)
    for folder in ('src', 'prisma'):
        server.update({'server/' + name: data for name, data in source_files(args.bayshore_root, folder)})
    for name in ('server_wangan.crt', 'server_wangan.key'):
        server['server/' + name] = assets[name]
    # Include the project's public license, not any local config or credentials.
    server['server/README.md'] = (args.bayshore_root / 'README.md').read_bytes()
    output_root = args.setup_root / 'releases'
    output_root.mkdir(exist_ok=True)
    records = []
    for label, entries in (('Client', client), ('Server', server)):
        name = f'Bayshore-WMMT6-{label}-Setup-v{args.version}.zip'
        digest = write_zip(output_root / name, entries)
        records.append(f'{digest}  {name}')
        print(f'{name}: {(output_root / name).stat().st_size:,} bytes, {len(entries)} files')
    (output_root / f'SHA256SUMS-v{args.version}.txt').write_text('\n'.join(records) + '\n', encoding='ascii')


if __name__ == '__main__':
    main()
