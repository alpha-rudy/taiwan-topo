#!/usr/bin/env python3
"""Re-encode a Mapbox terrain-RGB MBTiles (rio rgbify -b -10000 -i 0.1) in
place as Terrarium-encoded lossless WebP, the format style.json declares for
its raster-dem source ("encoding": "terrarium").

Terrarium stores whole metres in R and G (elevation + 32768 = R * 256 + G)
and the fraction in B. rio rgbify resamples bilinearly into the HGT's own
integer type (int16), so every value it writes is a whole metre: B is always
0, and the tiles compress to well under half the Mapbox PNGs with the same elevations.
A tile whose elevations are not whole metres is an error, not rounded away.

rio rgbify writes no bounds, so go-pmtiles would give the archive a whole-world
header. Write the source mosaic's extent as bounds (and its middle as center)
so the PMTiles header says where the elevations are.

Usage: dem-terrarium.py <tiles.mbtiles> <source.vrt>
"""
import io
import multiprocessing
import os
import sqlite3
import sys

import numpy as np
import rasterio
from PIL import Image


def _reencode_tile(row):
    rowid, z, x, y, data = row
    rgb = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"))
    # int32, in place where it can: with every core converting at once, the
    # int64 temporaries of a 512 px tile miss the CPU caches, and decoding and
    # converting a tile took ~90 ms instead of ~10 ms alone (int32: ~20 ms).
    tenths = rgb[..., 0].astype(np.int32) << 16   # (h + 10000) * 10
    tenths |= rgb[..., 1].astype(np.int32) << 8
    tenths |= rgb[..., 2]
    metres, rest = np.divmod(tenths, 10)
    if rest.any():
        raise ValueError(f"tile {z}/{x}/{y} has elevations that are not whole metres")
    metres += 32768 - 10000                       # h + 32768
    out = np.zeros(rgb.shape, np.uint8)
    out[..., 0] = metres >> 8
    out[..., 1] = metres & 255
    buf = io.BytesIO()
    # Lossless at any method and quality: both only set how hard libwebp looks
    # for a smaller file. Over every tile of Taiwan and Alps-Core, method 6
    # took 20 and 12 times as long as method 4, for files 0.15% and 0.43%
    # smaller.
    Image.fromarray(out, "RGB").save(buf, "WEBP", lossless=True, quality=100, method=4)
    return buf.getvalue(), rowid


def main():
    db = sqlite3.connect(sys.argv[1])
    # A scratch file that dem-build.sh deletes once converted: no rollback
    # journal, no syncs.
    db.execute("PRAGMA journal_mode=OFF")
    db.execute("PRAGMA synchronous=OFF")
    # rio rgbify's tiles table has no index, so an UPDATE by zoom/column/row
    # scans all of it (~30 ms a tile in Taiwan's), and this process runs them
    # one at a time. Update by rowid.
    rows = db.execute("SELECT rowid, zoom_level, tile_column, tile_row, tile_data FROM tiles").fetchall()
    # Encode each distinct PNG once, and store the WebP under every tile that
    # had it: 5039 of Taiwan's 5913 tiles are the same all-sea tile.
    by_png = {}
    for row in rows:
        by_png.setdefault(row[4], []).append(row[0])
    same = {rowids[0]: rowids for rowids in by_png.values()}
    distinct = [row for row in rows if row[0] in same]

    def store(tile_data, rowid):
        db.executemany("UPDATE tiles SET tile_data = ? WHERE rowid = ?",
                       [(tile_data, r) for r in same[rowid]])

    workers = max(1, int(os.environ.get("DEM_WORKERS") or os.cpu_count() or 1))
    workers = min(workers, len(distinct)) if distinct else 1
    try:
        if workers > 1:
            with multiprocessing.Pool(processes=workers) as pool:
                for tile_data, rowid in pool.imap_unordered(_reencode_tile, distinct, chunksize=4):
                    store(tile_data, rowid)
        else:
            for row in distinct:
                store(*_reencode_tile(row))
    except ValueError as err:
        db.close()
        sys.exit(str(err))
    db.execute("UPDATE metadata SET value = 'webp' WHERE name = 'format'")
    with rasterio.open(sys.argv[2]) as src:
        if src.crs is None or not src.crs.is_geographic:
            sys.exit(f"{sys.argv[2]} is not in geographic coordinates")
        w, s, e, n = src.bounds
    min_z = db.execute("SELECT MIN(zoom_level) FROM tiles").fetchone()[0]
    db.execute("DELETE FROM metadata WHERE name IN ('bounds', 'center')")
    db.executemany("INSERT INTO metadata (name, value) VALUES (?, ?)", [
        ("bounds", f"{w:.6f},{s:.6f},{e:.6f},{n:.6f}"),
        ("center", f"{(w + e) / 2:.6f},{(s + n) / 2:.6f},{min_z}"),
    ])
    # go-pmtiles convert reads the tiles back one at a time by zoom/column/row.
    # Without an index each read scans the table; VACUUM only made those scans
    # cheaper, by packing the table. Add the index the MBTiles spec suggests.
    db.execute("CREATE UNIQUE INDEX IF NOT EXISTS tile_index ON tiles (zoom_level, tile_column, tile_row)")
    db.commit()
    db.close()
    print(f"DEM: {len(rows)} tiles ({len(distinct)} distinct) re-encoded as Terrarium WebP")


if __name__ == "__main__":
    main()
