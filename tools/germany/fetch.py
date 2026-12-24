"""Download the real-world data for the Fulda Gap map. usage: fetch.py <folder>"""
import concurrent.futures as cf, math, os, sys, urllib.request
import pyarrow.dataset as ds, pyarrow.fs as fs, pyarrow.parquet as pq

RELEASE = "overturemaps-us-west-2/release/2026-12-16.0/"
W, S, E, N = 9.54, 50.45, 10.12, 50.83
TYPES = ["transportation/segment", "base/land_use", "base/land", "base/water", "base/land_cover",
         "base/infrastructure", "divisions/division", "divisions/division_boundary", "buildings/building"]
ZOOM = 13


def tile(lat, lon):
    n = 2 ** ZOOM
    return (lon + 180) / 360 * n, (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n


def main(out):
    os.makedirs(out + "/dem", exist_ok=True)
    s3 = fs.S3FileSystem(anonymous=True, region="us-west-2")
    box = ((ds.field("bbox", "xmin") < E) & (ds.field("bbox", "xmax") > W)
           & (ds.field("bbox", "ymin") < N) & (ds.field("bbox", "ymax") > S))
    for spec in TYPES:
        th, ty = spec.split("/")
        t = ds.dataset(f"{RELEASE}theme={th}/type={ty}/", filesystem=s3, format="parquet").to_table(filter=box)
        pq.write_table(t, f"{out}/{ty}.parquet")
        print(ty, t.num_rows, flush=True)
    x0, y0 = tile(50.86, 9.50)
    x1, y1 = tile(50.43, 10.16)

    def get(a):
        p = f"{out}/dem/{a[0]}_{a[1]}.png"
        if not os.path.exists(p):
            u = f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{ZOOM}/{a[0]}/{a[1]}.png"
            data = urllib.request.urlopen(u, timeout=60).read()
            open(p, "wb").write(data)
    todo = [(x, y) for x in range(int(x0), int(x1) + 1) for y in range(int(y0), int(y1) + 1)]
    with cf.ThreadPoolExecutor(12) as ex:
        list(ex.map(get, todo))


main(sys.argv[1])
