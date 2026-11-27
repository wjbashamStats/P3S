#!/usr/bin/env python3
"""
make_weekly_zip.py -- bundle the week's PFF rankings and futures for sending.

    python3 make_weekly_zip.py --week 13

Writes P3S_week<N>_pff_and_futures.zip beside the repo, laid out as:

    futures/futures_2026.csv
    pff_team_ranked/team_pff_grades_2026.csv
    pff_team_ranked/team_pff_grades_ranked_2026.csv
    pff_player_ranked/2026_<market>_season_ranked.csv   x5

Every file is read back out of the archive and parsed before the script
reports success, so a truncated or mis-zipped member fails here rather than
on the other end. Pure stdlib, like the rest of this project.
"""
import argparse, csv, io, os, sys, zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
MARKETS = ("passing", "rushing", "receiving", "defense", "blocking")

LAYOUT = [("futures", "futures_2026.csv")]
LAYOUT += [("pff_team_ranked", "team_pff_grades_2026.csv"),
           ("pff_team_ranked", "team_pff_grades_ranked_2026.csv")]
LAYOUT += [("pff_player_ranked", f"2026_{m}_season_ranked.csv") for m in MARKETS]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--week", type=int, required=True)
    ap.add_argument("--out-dir", default=ROOT)
    args = ap.parse_args()

    missing = [n for _, n in LAYOUT if not os.path.exists(os.path.join(ROOT, n))]
    if missing:
        sys.exit("missing, run the weekly rebuild first:\n  " + "\n  ".join(missing))

    out = os.path.join(args.out_dir, f"P3S_week{args.week}_pff_and_futures.zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for folder in dict.fromkeys(f for f, _ in LAYOUT):
            z.writestr(folder + "/", b"")
        for folder, name in LAYOUT:
            z.write(os.path.join(ROOT, name), f"{folder}/{name}")

    # read every member back and parse it
    print(f"{'member':52}{'rows':>7}{'cols':>6}")
    with zipfile.ZipFile(out) as z:
        bad = z.testzip()
        if bad:
            sys.exit(f"archive is corrupt at {bad}")
        for folder, name in LAYOUT:
            arc = f"{folder}/{name}"
            rows = list(csv.DictReader(io.StringIO(z.read(arc).decode("utf-8", "replace"))))
            if not rows:
                sys.exit(f"{arc} parsed to zero rows")
            disk = sum(1 for _ in open(os.path.join(ROOT, name), encoding="utf-8", errors="replace")) - 1
            if len(rows) != disk:
                sys.exit(f"{arc}: {len(rows)} rows in the zip against {disk} on disk")
            print(f"  {arc:50}{len(rows):>7}{len(rows[0]):>6}")
    print(f"\nwrote {out}  ({os.path.getsize(out)/1024/1024:.2f} MB, {len(LAYOUT)} files)")


if __name__ == "__main__":
    main()
