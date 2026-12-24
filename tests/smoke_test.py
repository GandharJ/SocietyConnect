"""End-to-end check of the API. Start the API with a fresh data file first."""
import calendar, json, sys, urllib.request, urllib.error
from datetime import datetime, timedelta, timezone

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

resident, other_flat, guard, admin, outsider, outsider_admin = [login(f"900000000{i}")[1] for i in range(1, 7)]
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

# ---- Admin: flats ----
check("resident cannot use admin API", call("GET", "/admin/flats", resident)[0], 403)
check("guard cannot add flat", call("POST", "/admin/flats", guard, {"number": "Z-1"})[0], 403)
check("admin API needs a token", call("GET", "/admin/flats")[0], 401)
status, flat = call("POST", "/admin/flats", admin, {"number": "A-103"})
check("admin adds flat", status, 201)
check("duplicate flat refused (any letter case)", call("POST", "/admin/flats", admin, {"number": "a-103"})[0], 409)
check("blank flat refused", call("POST", "/admin/flats", admin, {"number": "  "})[0], 400)
check("other society cannot see the new flat",
      "A-103" in [f["number"] for f in call("GET", "/admin/flats", outsider_admin)[1]], False)
check("same flat number allowed in another society",
      call("POST", "/admin/flats", outsider_admin, {"number": "A-103"})[0], 201)

# ---- Admin: residents ----
new = {"name": "New Resident", "phone": "9111111100", "flatId": flat["id"], "password": "Temp@1234"}
check("bad phone refused", call("POST", "/admin/residents", admin, {**new, "phone": "123"})[0], 400)
check("short password refused", call("POST", "/admin/residents", admin, {**new, "password": "short"})[0], 400)
check("blank name refused", call("POST", "/admin/residents", admin, {**new, "name": " "})[0], 400)
check("other society's flat refused", call("POST", "/admin/residents", admin, {**new, "flatId": 3})[0], 400)
check("guard cannot add resident", call("POST", "/admin/residents", guard, new)[0], 403)
status, created = call("POST", "/admin/residents", admin, new)
check("admin adds resident", status, 201)
check("duplicate phone refused", call("POST", "/admin/residents", admin, new)[0], 409)
check("existing demo phone refused", call("POST", "/admin/residents", admin, {**new, "phone": "9000000001"})[0], 409)
check("admin sees the resident",
      "New Resident" in [r["name"] for r in call("GET", "/admin/residents", admin)[1]], True)
check("other society's admin does not",
      "New Resident" in [r["name"] for r in call("GET", "/admin/residents", outsider_admin)[1]], False)
check("flat shows one resident",
      [f["residents"] for f in call("GET", "/admin/flats", admin)[1] if f["number"] == "A-103"], [1])

# ---- Temporary password ----
status, newbie = login("9111111100", "Temp@1234")
check("new resident can log in", status, 200)
check("must change password", call("GET", "/me", newbie)[1]["mustChangePassword"], True)
check("wrong current password refused",
      call("POST", "/me/password", newbie, {"currentPassword": "nope", "newPassword": "Better@1234"})[0], 400)
check("short new password refused",
      call("POST", "/me/password", newbie, {"currentPassword": "Temp@1234", "newPassword": "short"})[0], 400)
check("password changed",
      call("POST", "/me/password", newbie, {"currentPassword": "Temp@1234", "newPassword": "Better@1234"})[0], 204)
check("no longer must change password", call("GET", "/me", newbie)[1]["mustChangePassword"], False)
check("old password stops working", login("9111111100", "Temp@1234")[0], 401)
status, newbie = login("9111111100", "Better@1234")
check("new password works", status, 200)

# ---- Deactivate and reactivate ----
rid = created["id"]
check("other society cannot deactivate", call("POST", f"/admin/residents/{rid}/deactivate", outsider_admin)[0], 404)
check("guard cannot deactivate", call("POST", f"/admin/residents/{rid}/deactivate", guard)[0], 403)
check("cannot deactivate a guard", call("POST", "/admin/residents/3/deactivate", admin)[0], 404)
check("admin deactivates resident", call("POST", f"/admin/residents/{rid}/deactivate", admin)[0], 204)
check("deactivated resident is locked out at once", call("GET", "/visitors", newbie)[0], 401)
check("deactivated resident cannot log in", login("9111111100", "Better@1234")[0], 401)
check("admin reactivates resident", call("POST", f"/admin/residents/{rid}/activate", admin)[0], 204)
check("reactivated resident can log in", login("9111111100", "Better@1234")[0], 200)

# ---- Notices ----
def titles(token):
    return [n["title"] for n in call("GET", "/notices", token)[1]]

check("notices need a token", call("GET", "/notices")[0], 401)
check("resident sees the welcome notice", "Welcome to SocietyConnect" in titles(resident), True)
check("resident cannot post notice", call("POST", "/admin/notices", resident, {"title": "x", "body": "y"})[0], 403)
check("guard cannot post notice", call("POST", "/admin/notices", guard, {"title": "x", "body": "y"})[0], 403)
check("blank title refused", call("POST", "/admin/notices", admin, {"title": " ", "body": "y"})[0], 400)
check("blank message refused", call("POST", "/admin/notices", admin, {"title": "x", "body": ""})[0], 400)
check("too long title refused", call("POST", "/admin/notices", admin, {"title": "x" * 101, "body": "y"})[0], 400)
check("too long message refused", call("POST", "/admin/notices", admin, {"title": "x", "body": "y" * 1001})[0], 400)
status, notice = call("POST", "/admin/notices", admin, {"title": "Water off", "body": "10 am to 12 pm"})
check("admin posts notice", status, 201)
check("resident sees notice", "Water off" in titles(resident), True)
check("guard sees notice", "Water off" in titles(guard), True)
check("other society's guard does not", "Water off" in titles(outsider), False)
check("other society's admin does not", "Water off" in titles(outsider_admin), False)
check("newest notice is first", titles(resident)[0], "Water off")
nid = notice["id"]
check("other society cannot delete notice", call("DELETE", f"/admin/notices/{nid}", outsider_admin)[0], 404)
check("resident cannot delete notice", call("DELETE", f"/admin/notices/{nid}", resident)[0], 403)
check("admin deletes notice", call("DELETE", f"/admin/notices/{nid}", admin)[0], 204)
check("deleted notice is gone", "Water off" in titles(resident), False)
check("deleting again gives not found", call("DELETE", f"/admin/notices/{nid}", admin)[0], 404)

# ---- Complaints ----
issue = {"category": "Lift", "title": "Lift stuck", "description": "Lift B is stuck on floor 2"}
def complaint_titles(token):
    return [c["title"] for c in call("GET", "/complaints", token)[1]]

check("complaints need a token", call("GET", "/complaints")[0], 401)
check("guard cannot raise complaint", call("POST", "/complaints", guard, issue)[0], 403)
check("guard cannot list complaints", call("GET", "/complaints", guard)[0], 403)
check("admin cannot raise complaint", call("POST", "/complaints", admin, issue)[0], 403)
check("unknown category refused", call("POST", "/complaints", resident, {**issue, "category": "Pizza"})[0], 400)
check("numeric category refused", call("POST", "/complaints", resident, {**issue, "category": "7"})[0], 400)
check("blank title refused", call("POST", "/complaints", resident, {**issue, "title": " "})[0], 400)
check("too long title refused", call("POST", "/complaints", resident, {**issue, "title": "x" * 101})[0], 400)
check("blank description refused", call("POST", "/complaints", resident, {**issue, "description": ""})[0], 400)
status, raised = call("POST", "/complaints", resident, issue)
check("resident raises complaint", status, 201)
check("new complaint is Open", raised["status"], "Open")
cid = raised["id"]
check("resident sees own complaint", "Lift stuck" in complaint_titles(resident), True)
check("admin sees complaint", "Lift stuck" in complaint_titles(admin), True)
check("neighbour does not see complaint", "Lift stuck" in complaint_titles(other_flat), False)
check("other society's admin does not see complaint", "Lift stuck" in complaint_titles(outsider_admin), False)
check("owner opens complaint", call("GET", f"/complaints/{cid}", resident)[0], 200)
check("admin opens complaint", call("GET", f"/complaints/{cid}", admin)[0], 200)
check("neighbour cannot open complaint", call("GET", f"/complaints/{cid}", other_flat)[0], 404)
check("other society cannot open complaint", call("GET", f"/complaints/{cid}", outsider_admin)[0], 404)

check("neighbour cannot comment", call("POST", f"/complaints/{cid}/comments", other_flat, {"text": "hi"})[0], 404)
check("other society cannot comment", call("POST", f"/complaints/{cid}/comments", outsider_admin, {"text": "hi"})[0], 404)
check("blank comment refused", call("POST", f"/complaints/{cid}/comments", resident, {"text": " "})[0], 400)
check("resident comments", call("POST", f"/complaints/{cid}/comments", resident, {"text": "Please hurry"})[0], 201)
check("admin comments", call("POST", f"/complaints/{cid}/comments", admin, {"text": "Technician called"})[0], 201)
detail = call("GET", f"/complaints/{cid}", resident)[1]
check("comments in order with roles", [c["role"] for c in detail["comments"]], ["Resident", "Admin"])
check("list shows comment count",
      [c["comments"] for c in call("GET", "/complaints", admin)[1] if c["id"] == cid], [2])

check("resident cannot change status", call("POST", f"/admin/complaints/{cid}/status", resident, {"status": "Resolved"})[0], 403)
check("guard cannot change status", call("POST", f"/admin/complaints/{cid}/status", guard, {"status": "Resolved"})[0], 403)
check("other society cannot change status", call("POST", f"/admin/complaints/{cid}/status", outsider_admin, {"status": "Resolved"})[0], 404)
check("unknown status refused", call("POST", f"/admin/complaints/{cid}/status", admin, {"status": "Done"})[0], 400)
check("admin sets InProgress", call("POST", f"/admin/complaints/{cid}/status", admin, {"status": "InProgress"})[0], 204)
check("status is InProgress", call("GET", f"/complaints/{cid}", resident)[1]["complaint"]["status"], "InProgress")
check("admin sets Resolved", call("POST", f"/admin/complaints/{cid}/status", admin, {"status": "Resolved"})[0], 204)
check("status is Resolved", call("GET", f"/complaints/{cid}", resident)[1]["complaint"]["status"], "Resolved")

# ---- Maintenance bills ----
today = (datetime.now(timezone.utc) + timedelta(hours=5.5)).date()

def months_ago(n):
    index = today.year * 12 + (today.month - 1) - n
    return index // 12, index % 12 + 1

def last_day(year, month):
    return f"{year}-{month:02d}-{calendar.monthrange(year, month)[1]}"

def bills_of(token, year, month):
    return call("GET", f"/admin/bills?year={year}&month={month}", token)[1]

check("bills need a token", call("GET", "/bills")[0], 401)
check("guard cannot see resident bills", call("GET", "/bills", guard)[0], 403)
check("admin cannot use resident bills", call("GET", "/bills", admin)[0], 403)
check("resident cannot use admin bills", call("GET", "/admin/bills", resident)[0], 403)

status, settings = call("GET", "/admin/billing/settings", admin)
check("admin sees monthly amount", (status, settings["amount"]), (200, 2500))
check("fine rule is 12 percent after 2 months", (settings["fineRatePercent"], settings["fineAfterMonths"]), (12, 2))
check("other society has its own amount", call("GET", "/admin/billing/settings", outsider_admin)[1]["amount"], 2000)
check("zero amount refused", call("PUT", "/admin/billing/settings", admin, {"amount": 0})[0], 400)
check("negative amount refused", call("PUT", "/admin/billing/settings", admin, {"amount": -5})[0], 400)
check("resident cannot set amount", call("PUT", "/admin/billing/settings", resident, {"amount": 100})[0], 403)

flat_count = len(call("GET", "/admin/flats", admin)[1])
other_flat_count = len(call("GET", "/admin/flats", outsider_admin)[1])
old_y, old_m = months_ago(4)      # more than 2 months late, so fined
mid_y, mid_m = months_ago(1)      # late, but not yet fined
cur_y, cur_m = months_ago(0)      # not due yet
check("resident cannot generate bills", call("POST", "/admin/bills/generate", resident, {"year": cur_y, "month": cur_m})[0], 403)
check("invalid month refused", call("POST", "/admin/bills/generate", admin, {"year": 2026, "month": 13})[0], 400)
check("year too early refused", call("POST", "/admin/bills/generate", admin, {"year": 1999, "month": 1})[0], 400)
fy, fm = months_ago(-2)
check("two months ahead refused", call("POST", "/admin/bills/generate", admin, {"year": fy, "month": fm})[0], 400)

status, made = call("POST", "/admin/bills/generate", admin, {"year": old_y, "month": old_m})
check("bills generated for every flat", (status, made["created"]), (200, flat_count))
status, again = call("POST", "/admin/bills/generate", admin, {"year": old_y, "month": old_m})
check("generating twice creates no duplicates", (status, again["created"], again["skipped"]), (200, 0, flat_count))
call("POST", "/admin/bills/generate", admin, {"year": mid_y, "month": mid_m})
call("POST", "/admin/bills/generate", admin, {"year": cur_y, "month": cur_m})
check("other society's bills are separate",
      call("POST", "/admin/bills/generate", outsider_admin, {"year": old_y, "month": old_m})[1]["created"], other_flat_count)
check("other society's admin sees only own bills", len(bills_of(outsider_admin, old_y, old_m)), other_flat_count)

old_bill = bills_of(admin, old_y, old_m)[0]
mid_bill = bills_of(admin, mid_y, mid_m)[0]
cur_bill = bills_of(admin, cur_y, cur_m)[0]
check("old bill has 12% fine", (old_bill["amount"], old_bill["fine"], old_bill["total"], old_bill["status"]),
      (2500, 300, 2800, "Overdue"))
check("one month late bill has no fine yet", (mid_bill["fine"], mid_bill["status"]), (0, "Overdue"))
check("current bill is simply due", (cur_bill["fine"], cur_bill["total"], cur_bill["status"]), (0, 2500, "Due"))
check("due date is the last day of the month", old_bill["dueDate"], last_day(old_y, old_m))

mine = call("GET", "/bills", resident)[1]
check("resident sees only own flat", {b["flat"] for b in mine}, {"A-101"})
check("resident sees one bill per month", len(mine), 3)
check("resident sees the fine", [b["total"] for b in mine if b["year"] == old_y and b["month"] == old_m], [2800])
neighbour = call("GET", "/bills", other_flat)[1]
check("neighbour sees different bills", {b["flat"] for b in neighbour}, {"A-102"})
check("other society's resident side sees none of ours",
      {b["id"] for b in mine}.isdisjoint({b["id"] for b in call("GET", "/admin/bills", outsider_admin)[1]}), True)

# Changing one bill's amount
cur_id = cur_bill["id"]
check("resident cannot change amount", call("POST", f"/admin/bills/{cur_id}/amount", resident, {"amount": 1})[0], 403)
check("other society cannot change amount", call("POST", f"/admin/bills/{cur_id}/amount", outsider_admin, {"amount": 1800})[0], 404)
check("zero bill amount refused", call("POST", f"/admin/bills/{cur_id}/amount", admin, {"amount": 0})[0], 400)
check("admin changes one bill", call("POST", f"/admin/bills/{cur_id}/amount", admin, {"amount": 1800})[0], 204)
check("bill shows new amount", [b["amount"] for b in bills_of(admin, cur_y, cur_m) if b["id"] == cur_id], [1800])
check("new default amount leaves existing bills alone", call("PUT", "/admin/billing/settings", admin, {"amount": 2600})[0], 204)
check("regenerating keeps existing bills", call("POST", "/admin/bills/generate", admin, {"year": cur_y, "month": cur_m})[1]["created"], 0)
call("PUT", "/admin/billing/settings", admin, {"amount": 2500})

# Paying
old_id, mid_id = old_bill["id"], mid_bill["id"]
check("resident cannot mark paid", call("POST", f"/admin/bills/{old_id}/pay", resident, {"method": "Cash"})[0], 403)
check("other society cannot mark paid", call("POST", f"/admin/bills/{old_id}/pay", outsider_admin, {"method": "Cash"})[0], 404)
check("unknown method refused", call("POST", f"/admin/bills/{old_id}/pay", admin, {"method": "Bitcoin"})[0], 400)
tomorrow = (today + timedelta(days=1)).isoformat()
check("future payment date refused", call("POST", f"/admin/bills/{old_id}/pay", admin, {"method": "Cash", "paidOn": tomorrow})[0], 400)
status, paid = call("POST", f"/admin/bills/{old_id}/pay", admin, {"method": "Cash"})
check("late payment keeps the fine", (status, paid["status"], paid["fine"], paid["total"], paid["method"]), (200, "Paid", 300, 2800, "Cash"))
check("paying twice refused", call("POST", f"/admin/bills/{old_id}/pay", admin, {"method": "Cash"})[0], 409)
check("paid bill amount cannot change", call("POST", f"/admin/bills/{old_id}/amount", admin, {"amount": 100})[0], 409)
status, paid = call("POST", f"/admin/bills/{mid_id}/pay", admin, {"method": "Upi"})
check("recent bill paid without fine", (status, paid["fine"], paid["method"]), (200, 0, "Upi"))
check("unpaid filter hides paid bills",
      {b["id"] for b in call("GET", "/admin/bills?unpaid=true", admin)[1]}.isdisjoint({old_id, mid_id}), True)

# Paying an old bill on time (back-dated) means no fine
very_y, very_m = months_ago(5)
call("POST", "/admin/bills/generate", admin, {"year": very_y, "month": very_m})
neighbour_bill = [b for b in bills_of(admin, very_y, very_m) if b["flat"] == "A-102"][0]
status, paid = call("POST", f"/admin/bills/{neighbour_bill['id']}/pay", admin,
                    {"method": "Cheque", "paidOn": last_day(very_y, very_m)})
check("back-dated on-time payment has no fine", (status, paid["fine"], paid["total"]), (200, 0, 2500))
check("before the bill month refused",
      call("POST", f"/admin/bills/{bills_of(admin, very_y, very_m)[0]['id']}/pay", admin,
           {"method": "Cash", "paidOn": last_day(*months_ago(7))})[0], 400)
check("resident sees paid bill", [b["status"] for b in call("GET", "/bills", other_flat)[1]
                                   if b["year"] == very_y and b["month"] == very_m], ["Paid"])

# ---- Visitor passes ----
tomorrow = (today + timedelta(days=1)).isoformat()
yesterday = (today - timedelta(days=1)).isoformat()
guest = {"guestName": "Courier Ravi", "phone": "9333333333"}

check("passes need a token", call("GET", "/passes")[0], 401)
check("guard cannot create pass", call("POST", "/passes", guard, guest)[0], 403)
check("admin cannot create pass", call("POST", "/passes", admin, guest)[0], 403)
check("guard cannot list resident passes", call("GET", "/passes", guard)[0], 403)
check("blank guest name refused", call("POST", "/passes", resident, {**guest, "guestName": " "})[0], 400)
check("start in the past refused", call("POST", "/passes", resident, {**guest, "validFrom": yesterday})[0], 400)
check("end before start refused",
      call("POST", "/passes", resident, {**guest, "validFrom": tomorrow, "validTo": today.isoformat()})[0], 400)
too_long = (today + timedelta(days=31)).isoformat()
check("pass longer than 31 days refused", call("POST", "/passes", resident, {**guest, "validTo": too_long})[0], 400)
check("zero uses refused", call("POST", "/passes", resident, {**guest, "maxUses": 0})[0], 400)
check("too many uses refused", call("POST", "/passes", resident, {**guest, "maxUses": 21})[0], 400)

status, single = call("POST", "/passes", resident, guest)
check("resident creates single-use pass", status, 201)
check("code has 6 digits", (len(single["code"]), single["code"].isdigit()), (6, True))
check("new pass is valid", (single["status"], single["flat"], single["uses"], single["maxUses"]), ("Valid", "A-101", 0, 1))
code = single["code"]
check("resident sees own pass", code in [x["code"] for x in call("GET", "/passes", resident)[1]], True)
check("neighbour does not see it", code in [x["code"] for x in call("GET", "/passes", other_flat)[1]], False)

check("resident cannot look up codes", call("GET", f"/passes/lookup/{code}", resident)[0], 403)
check("malformed code refused", call("GET", "/passes/lookup/12", guard)[0], 400)
check("unknown code not found", call("GET", "/passes/lookup/000000", guard)[0], 404)
check("other society's guard cannot find it", call("GET", f"/passes/lookup/{code}", outsider)[0], 404)
status, found = call("GET", f"/passes/lookup/{code}", guard)
check("guard looks up pass", (status, found["guestName"], found["flat"], found["status"]), (200, "Courier Ravi", "A-101", "Valid"))

check("resident cannot redeem", call("POST", "/passes/redeem", resident, {"code": code})[0], 403)
check("other society's guard cannot redeem", call("POST", "/passes/redeem", outsider, {"code": code})[0], 404)
check("bad code refused on redeem", call("POST", "/passes/redeem", guard, {"code": "abc"})[0], 400)
status, entered = call("POST", "/passes/redeem", guard, {"code": code})
check("guard checks guest in", (status, entered["status"], entered["flat"], entered["name"]), (201, "CheckedIn", "A-101", "Courier Ravi"))
check("single-use pass cannot be used twice", call("POST", "/passes/redeem", guard, {"code": code})[0], 409)
check("lookup shows used up", call("GET", f"/passes/lookup/{code}", guard)[1]["status"], "Used up")
check("resident sees the guest in visitors", "Courier Ravi" in [v["name"] for v in call("GET", "/visitors", resident)[1]], True)
check("neighbour does not", "Courier Ravi" in [v["name"] for v in call("GET", "/visitors", other_flat)[1]], False)
check("guard checks guest out", call("POST", f"/visitors/{entered['id']}/checkout", guard)[1]["status"], "CheckedOut")

status, multi = call("POST", "/passes", resident, {**guest, "guestName": "Cook", "maxUses": 2})
check("multi-use pass created", (status, multi["maxUses"]), (201, 2))
check("multi-use first entry", call("POST", "/passes/redeem", guard, {"code": multi["code"]})[0], 201)
check("multi-use second entry", call("POST", "/passes/redeem", guard, {"code": multi["code"]})[0], 201)
check("multi-use third entry refused", call("POST", "/passes/redeem", guard, {"code": multi["code"]})[0], 409)

status, later = call("POST", "/passes", resident, {**guest, "guestName": "Tomorrow guest", "validFrom": tomorrow, "validTo": tomorrow})
check("future pass created", status, 201)
check("future pass not started", call("GET", f"/passes/lookup/{later['code']}", guard)[1]["status"], "Not started")
check("future pass cannot be used yet", call("POST", "/passes/redeem", guard, {"code": later["code"]})[0], 409)

status, doomed = call("POST", "/passes", resident, {**guest, "guestName": "Cancelled guest"})
check("neighbour cannot cancel pass", call("POST", f"/passes/{doomed['id']}/cancel", other_flat)[0], 404)
check("guard cannot cancel pass", call("POST", f"/passes/{doomed['id']}/cancel", guard)[0], 403)
check("resident cancels pass", call("POST", f"/passes/{doomed['id']}/cancel", resident)[0], 204)
check("cancelling again is fine", call("POST", f"/passes/{doomed['id']}/cancel", resident)[0], 204)
check("lookup shows cancelled", call("GET", f"/passes/lookup/{doomed['code']}", guard)[1]["status"], "Cancelled")
check("cancelled pass cannot be used", call("POST", "/passes/redeem", guard, {"code": doomed["code"]})[0], 409)

codes = []
for _ in range(45):
    codes.append(login("9000000001", "nope")[0])
    if codes[-1] == 429:
        break
check("repeated logins are rate limited", 429 in codes, True)
if 429 not in codes:
    print("  status codes seen:", codes)

print(f"\n{failures} failure(s)")
sys.exit(1 if failures else 0)
