"""End-to-end check of the API. Start the API with a fresh data file first."""
import json, sys, urllib.request, urllib.error

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:5000"
failures = 0

def call(method, path, token=None, body=None):
    req = urllib.request.Request(BASE + path, method=method,
                                 data=json.dumps(body).encode() if body else None)
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req) as r:
            return r.status, json.loads(r.read() or "null")
    except urllib.error.HTTPError as e:
        raw = e.read()
        return e.code, json.loads(raw) if raw else None

def check(label, got, want):
    global failures
    ok = got == want
    failures += not ok
    print(("PASS " if ok else "FAIL ") + label + ("" if ok else f" (got {got}, want {want})"))

def login(phone, password="Demo@123"):
    status, body = call("POST", "/auth/login", body={"phone": phone, "password": password})
    return status, (body or {}).get("accessToken")

resident, other_flat, guard, admin, outsider = [login(f"900000000{i}")[1] for i in range(1, 6)]
check("all demo users can log in", all([resident, other_flat, guard, admin, outsider]), True)
check("wrong password refused", login("9000000001", "nope")[0], 401)
check("no token refused", call("GET", "/visitors")[0], 401)

visitor = {"flatId": 1, "name": "Courier", "phone": "9111111111", "purpose": "Parcel"}
check("resident cannot register visitor", call("POST", "/visitors", resident, visitor)[0], 403)
check("blank name refused", call("POST", "/visitors", guard, {**visitor, "name": " "})[0], 400)
check("other society's flat refused", call("POST", "/visitors", guard, {**visitor, "flatId": 3})[0], 400)
status, v = call("POST", "/visitors", guard, visitor)
check("guard registers visitor", status, 201)
path = f"/visitors/{v['id']}"

check("cannot check in before approval", call("POST", path + "/checkin", guard)[0], 409)
check("guard cannot approve", call("POST", path + "/approve", guard)[0], 403)
check("other flat cannot approve", call("POST", path + "/approve", other_flat)[0], 404)
check("other flat cannot see visitor", call("GET", "/visitors", other_flat)[1], [])
check("other society cannot see visitor", call("GET", "/visitors", outsider)[1], [])
check("other society cannot check in", call("POST", path + "/checkin", outsider)[0], 404)
check("resident sees visitor", len(call("GET", "/visitors", resident)[1]), 1)
check("resident approves", call("POST", path + "/approve", resident)[1]["status"], "Approved")
check("cannot reject after approval", call("POST", path + "/reject", resident)[0], 409)
check("guard checks in", call("POST", path + "/checkin", guard)[1]["status"], "CheckedIn")
check("guard checks out", call("POST", path + "/checkout", guard)[1]["status"], "CheckedOut")
check("admin sees history", len(call("GET", "/visitors", admin)[1]), 1)
codes = [login("9000000001", "nope")[0] for _ in range(6)]
check("repeated logins are rate limited", 429 in codes, True)

print(f"\n{failures} failure(s)")
sys.exit(1 if failures else 0)
