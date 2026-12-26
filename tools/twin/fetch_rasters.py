"""Reads only our window of the tree-height and satellite files over the net (approved downloads), onto the world grid."""
import sys, numpy as np, rasterio
from rasterio.warp import reproject, Resampling
from rasterio.transform import from_origin
from rasterio.vrt import WarpedVRT
from common import *
os.environ.update(GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR", CPL_VSIL_CURL_ALLOWED_EXTENSIONS=".tif", GDAL_HTTP_MULTIPLEX="YES", GDAL_CACHEMAX="512", GDAL_HTTP_MAX_RETRY="4")
def window(url, res, bands, how):
    W, H = int((X1 - X0) / res), int((Z1 - Z0) / res)
    out = np.zeros((bands, H, W), np.uint8); step = int(2048 / res)
    with rasterio.open("/vsicurl/" + url) as src, WarpedVRT(src, crs="EPSG:32644", transform=from_origin(E0 + X0, N0 - Z0, res, res), width=W, height=H, resampling=how) as v:
        from rasterio.windows import Window
        for r in range(0, H, step):
            for c in range(0, W, step):
                w = Window(c, r, min(step, W - c), min(step, H - r)); out[:, r:r + step, c:c + step] = v.read(list(range(1, bands + 1)), window=w)
            print(url[-24:], r, "/", H, flush=True)
    return out
if sys.argv[1] == "sat":
    a = window("https://sentinel-cogs.s3.us-west-2.amazonaws.com/sentinel-s2-l2a-cogs/44/R/LT/2026/10/S2C_44RLT_20261027_0_L2A/TCI.tif", 8, 3, Resampling.cubic)
    np.save(RAW + "/satellite/sat8.npy", a); print("satellite", a.shape, a.mean(axis=(1, 2)))
elif sys.argv[1] == "far":        # the hills around, 64 m
    from PIL import Image
    from rasterio.windows import from_bounds
    with rasterio.open("/vsicurl/https://sentinel-cogs.s3.us-west-2.amazonaws.com/sentinel-s2-l2a-cogs/44/R/LT/2026/10/S2C_44RLT_20261027_0_L2A/TCI.tif") as src:      # already UTM 44 N; reads its small overviews
        a = src.read([1, 2, 3], window=from_bounds(E0 - 45056, N0 - 24576, E0 + 45056, N0 + 61440, src.transform), out_shape=(3, 1344, 1408), resampling=Resampling.average, boundless=True, fill_value=0)
    Image.fromarray(a.transpose(1, 2, 0)).save(OUT + "/far_sat.png"); print("far", a.shape, a.mean(axis=(1, 2)), "empty", (a.sum(axis=0) == 0).mean())
else:
    # tree heights, 1 m: strips of rows side by side, stored as one flat file (uint8, metres x 5)
    from concurrent.futures import ThreadPoolExecutor
    from rasterio.windows import Window
    W, H, B = X1 - X0, Z1 - Z0, 512; path = RAW + "/trees/chm.u8"
    if not os.path.exists(path): np.memmap(path, np.uint8, "w+", shape=(H, W))[:] = 0
    out = np.memmap(path, np.uint8, "r+", shape=(H, W)); split = int(round(float(to_world(79.453125, 29.2)[0]))) - X0
    def strip(job):
        q, r, c0, c1 = job
        with rasterio.open("/vsicurl/https://dataforgood-fb-data.s3.amazonaws.com/forests/v1/alsgedi_global_v6_float/chm/%s.tif" % q) as src, \
             WarpedVRT(src, crs="EPSG:32644", transform=from_origin(E0 + X0, N0 - Z0, 1, 1), width=W, height=H, resampling=Resampling.nearest, src_nodata=255, nodata=0) as v:
            a = v.read(1, window=Window(c0, r, c1 - c0, min(B, H - r)))
        t = np.clip(np.nan_to_num(a.astype(np.float32)) * 5, 0, 255).astype(np.uint8)
        o = out[r:r + B, c0:c1]; o[:] = np.maximum(o, t); print(q, r, src.dtypes, t.max() / 5, flush=True)
    jobs = [(q, r, c, min(c + 4096, W)) for r in range(0, H, B) for q, a, b in (("123130200", 0, split + 120), ("123130201", split - 120, W)) for c in range(max(a, 0) // 4096 * 4096 if q[-1] == "0" else max(a, 0), b, 4096)]
    print(len(jobs), "strips, split at", split, flush=True)
    with ThreadPoolExecutor(16) as ex: list(ex.map(strip, jobs))
    out.flush(); print("done: covered by trees over 3 m", round(float((out[::4, ::4] > 15).mean()), 3), "tallest", out[::4, ::4].max() / 5)
