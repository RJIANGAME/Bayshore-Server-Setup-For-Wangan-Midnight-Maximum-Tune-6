"""Run beside BayshoreDatabaseEditor.pyw on the server. No database writes."""
import hashlib
import json
import os
from pathlib import Path
import runpy
import tempfile
from tkinter import Tk, filedialog, messagebox

QUERY = '''SELECT u.id, u."accessCode", u."chipId", c.name, c.model, c."tunePower", c."tuneHandling"
FROM "User" u LEFT JOIN "Car" c ON c."userId"=u.id ORDER BY u.id,c."carId";'''


def catalog(records):
    for player, code, chip, name, model, power, handling in records:
        if not code or not chip:
            continue
        fingerprint = hashlib.sha256(f"{code}|{chip.upper()}".encode("ascii")).hexdigest().upper()
        yield dict(Player=str(player), Match=fingerprint, Car=name, Model=model, Power=power, Handling=handling)


def main():
    root = Tk()
    root.withdraw()
    try:
        editor = Path(__file__).with_name("BayshoreDatabaseEditor.pyw")
        if not editor.is_file():
            raise RuntimeError("Copy this file into the server database-editor folder first.")
        tools = runpy.run_path(str(editor))
        try:
            server = tools["find_server_root"]()
        except RuntimeError:
            folder = filedialog.askdirectory(title="Choose the configured server folder")
            if not folder:
                return
            server = tools["find_server_root"](Path(folder))
        target = filedialog.asksaveasfilename(title="Private player catalog for trusted clients",
                                              initialfile="Players.taplist", defaultextension=".taplist",
                                              filetypes=[("Tap catalog", "*.taplist")])
        if not target:
            return
        _, rows = tools["BayshoreDatabase"](server).query(QUERY)
        encoded = json.dumps(list(catalog(rows)), ensure_ascii=False).encode("utf-8")
        if len(encoded) > 8000000:
            raise RuntimeError("Catalog exceeds the 8 MB client limit.")
        with tempfile.NamedTemporaryFile(dir=Path(target).parent, delete=False) as temp:
            temp.write(encoded)
        try:
            os.replace(temp.name, target)
        finally:
            Path(temp.name).unlink(missing_ok=True)
        messagebox.showinfo("Bayshore Tap", "Catalog exported. Share only with trusted players.")
    except Exception as exc:
        messagebox.showerror("Bayshore Tap", str(exc))
    finally:
        root.destroy()


if __name__ == "__main__":
    main()
