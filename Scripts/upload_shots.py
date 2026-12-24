#!/usr/bin/env python3
"""Upload App Store screenshots via ASC API (chunked asset upload).
Usage: upload_shots.py <versionLocalizationId> <displayType> <file1.png> [file2.png ...]
Example displayType: APP_IPHONE_69 (1320x2868)
"""
import hashlib, json, os, sys, urllib.request, urllib.error
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asc

BASE = asc.BASE

def req(method, path, body=None):
    r = urllib.request.Request(BASE + path, data=body, method=method)
    r.add_header("Authorization", "Bearer " + asc.make_jwt())
    if body:
        r.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(r) as resp:
            t = resp.read().decode()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        print("HTTP", e.code, e.read().decode()[:400]); sys.exit(3)

def main():
    loc_id, display = sys.argv[1], sys.argv[2]
    files = sys.argv[3:]
    # find or create the screenshot set
    sets = req("GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets?limit=50")
    set_id = None
    for s in sets.get("data", []):
        if s["attributes"]["screenshotDisplayType"] == display:
            set_id = s["id"]; break
    if not set_id:
        created = req("POST", "/v1/appScreenshotSets", json.dumps({"data": {
            "type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": display},
            "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}
        }).encode())
        set_id = created["data"]["id"]
        print("created set", set_id)
    else:
        print("using set", set_id)
    for path in files:
        name = os.path.basename(path)
        data = open(path, "rb").read()
        res = req("POST", "/v1/appScreenshots", json.dumps({"data": {
            "type": "appScreenshots",
            "attributes": {"fileName": name, "fileSize": len(data)},
            "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}
        }).encode())
        shot = res["data"]
        for op in shot["attributes"]["uploadOperations"]:
            chunk = data[op["offset"]:op["offset"] + op["length"]]
            u = urllib.request.Request(op["url"], data=chunk, method=op["method"])
            for h in op["requestHeaders"]:
                u.add_header(h["name"], h["value"])
            with urllib.request.urlopen(u) as resp:
                resp.read()
        md5 = hashlib.md5(data).hexdigest()
        req("PATCH", f"/v1/appScreenshots/{shot['id']}", json.dumps({"data": {
            "type": "appScreenshots", "id": shot["id"],
            "attributes": {"uploaded": True, "sourceFileChecksum": md5}}}).encode())
        print("uploaded", name)
    final = req("GET", f"/v1/appScreenshotSets/{set_id}/appScreenshots?limit=20")
    for s in final.get("data", []):
        a = s["attributes"]
        print(" -", a["fileName"], a.get("assetDeliveryState", {}).get("state"))
    print("DONE set", set_id)

if __name__ == "__main__":
    main()
