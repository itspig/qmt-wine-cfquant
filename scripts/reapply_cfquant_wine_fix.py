#!/usr/bin/env python3
"""Reapply the Wine-compatibility fixes to installed cfquant runtime_services.py.

The fixes live in site-packages and are overwritten by a cfquant package upgrade.
Usage:
    python3 reapply_cfquant_wine_fix.py --check
    python3 reapply_cfquant_wine_fix.py --apply
    python3 reapply_cfquant_wine_fix.py --apply --path /path/to/runtime_services.py
"""

import argparse
import datetime
import pathlib
import shutil
import sys

DEFAULT_PATH = pathlib.Path(
    "/work/pack/python312/Lib/site-packages/cfquant/runtime_services.py"
)

OLD_STATUS = '''            if not running:
                try:
                    status_pid = int((self._status or {}).get("pid") or 0)
                except Exception:
                    status_pid = 0
                if status_pid:
                    status_details = process_details_by_pid([status_pid])
'''

NEW_STATUS = '''            if not running:
                try:
                    status_pid = int((self._status or {}).get("pid") or 0)
                except Exception:
                    status_pid = 0
                status_data = self._status or {}
                if status_data.get("running") is True and status_data.get("channel_activity"):
                    running = True
                    process_pid = status_pid or None
                if not running and status_pid:
                    status_details = process_details_by_pid([status_pid])
'''

STATUS_MARKER = 'status_data.get("running") is True and status_data.get("channel_activity")'

OLD_POWERSHELL = '''def run_powershell_json(script, timeout=3.0):
    if os.name != "nt":
        return []
    command = [
'''

NEW_POWERSHELL = '''def run_powershell_json(script, timeout=3.0):
    if os.name != "nt":
        return []
    # Wine: avoid spawning the optional PowerShell probe from service threads.
    # The main os.getppid/PssCaptureSnapshot fix is in PipeHubManager.status().
    if os.environ.get("CFQUANT_DISABLE_POWERSHELL", "1") == "1":
        return []
    command = [
'''

POWERSHELL_MARKER = 'CFQUANT_DISABLE_POWERSHELL'

OLD_OWNED_PARENT = '''                    owned_parent = (status_pid == int(os.environ.get("CFQUANT_CENTER_PARENT_PID") or 0)
                                    and status_pid == os.getppid())
'''

NEW_OWNED_PARENT = '''                    # Wine: do not call os.getppid() (CPython 3.12 uses PssCaptureSnapshot).
                    owned_parent = False
'''

OWNED_PARENT_MARKER = '# Wine: do not call os.getppid()'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--path", type=pathlib.Path, default=DEFAULT_PATH)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true", help="only report whether both fixes are present")
    group.add_argument("--apply", action="store_true", help="apply missing fixes (default: check)")
    args = parser.parse_args()

    path = args.path
    if not path.is_file():
        print("ERROR: file not found: %s" % path, file=sys.stderr)
        return 2
    original = path.read_text(encoding="utf-8")
    text = original

    if STATUS_MARKER in text:
        status_state = "already"
    elif OLD_STATUS in text:
        text = text.replace(OLD_STATUS, NEW_STATUS, 1)
        status_state = "missing"
    else:
        print("ERROR: PipeHubManager.status() code pattern not found; inspect %s" % path, file=sys.stderr)
        return 3

    if POWERSHELL_MARKER in text:
        powershell_state = "already"
    elif OLD_POWERSHELL in text:
        text = text.replace(OLD_POWERSHELL, NEW_POWERSHELL, 1)
        powershell_state = "missing"
    else:
        print("ERROR: run_powershell_json() code pattern not found; inspect %s" % path, file=sys.stderr)
        return 4

    if OWNED_PARENT_MARKER in text:
        owned_parent_state = "already"
    elif OLD_OWNED_PARENT in text:
        text = text.replace(OLD_OWNED_PARENT, NEW_OWNED_PARENT, 1)
        owned_parent_state = "missing"
    else:
        print("ERROR: PipeHubManager.status() owned_parent pattern not found; inspect %s" % path, file=sys.stderr)
        return 5

    print("path=%s" % path)
    print("PipeHubManager.status(): %s" % status_state)
    print("PipeHubManager.status() owned_parent: %s" % owned_parent_state)
    print("run_powershell_json(): %s" % powershell_state)

    if updated_comment_old in text:
        # Keep the older, inaccurate comment from being reintroduced by a patch.
        text = text.replace(updated_comment_old, updated_comment_new, 1)

    if args.apply and text != original:
        stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        backup = path.with_name(path.name + ".bak_wine_fix_" + stamp)
        shutil.copy2(path, backup)
        path.write_text(text, encoding="utf-8")
        print("APPLIED; backup=%s" % backup)
        return 0
    if args.apply:
        print("ALREADY PATCHED; no write")
        return 0
    return 0 if (status_state == "already" and owned_parent_state == "already"
                 and powershell_state == "already") else 1


# Older wording in the Python comment; only replace if present after a patch.
updated_comment_old = '''    # Wine: spawning powershell via subprocess from service threads triggers
    # CPython fatal errors (PssCaptureSnapshot); this probe is optional.
'''
updated_comment_new = '''    # Wine: avoid spawning the optional PowerShell probe from service threads.
    # The main os.getppid/PssCaptureSnapshot fix is in PipeHubManager.status().
'''

if __name__ == "__main__":
    sys.exit(main())
