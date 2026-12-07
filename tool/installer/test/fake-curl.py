#!/usr/bin/env python3
# A stand-in for curl and for the Cloudflare account, for test/prepare.sh.
# State: $FAKE/state.json. Every call is logged to $FAKE/calls, every
# argument to $FAKE/argv. $FAKE/fail holds "METHOD regex" lines that
# answer with success false; $FAKE/tamper, tamper-policy and tamper-dns
# hold JSON merged into every application, policy or record that is made.
# A URL that is not the API's is an unsigned request to a hub's hostname.
import json, os, re, sys
from urllib.parse import urlparse, parse_qs

F = os.environ["FAKE"]
args = sys.argv[1:]
open(F + "/argv", "a").write(" ".join(args) + "\n")
method, data, url, hdr = "GET", None, None, ""
i = 0
while i < len(args):
    a = args[i]
    if a == "-X":
        method = args[i + 1]; i += 2
    elif a == "-H":
        v = args[i + 1]
        if v.startswith("@"):
            hdr = open(v[1:]).read()
        i += 2
    elif a == "--data":
        data = json.load(open(args[i + 1][1:])); i += 2
    elif a == "-K":
        url = re.search(r'url = "(.*)"', open(args[i + 1]).read()).group(1); i += 2
    elif a in ("-m", "-o", "-w"):
        i += 2
    elif a.startswith("-"):
        i += 1
    else:
        url = a; i += 1
u = urlparse(url)
path = u.path.replace("/client/v4", "", 1)
q = parse_qs(u.query)
open(F + "/calls", "a").write("%s %s\n" % (method, path))


def flagged(name):
    try:
        for line in open(F + "/" + name).read().splitlines():
            m, rx = line.split(" ", 1)
            if m == method and re.search(rx, path + "?" + u.query):
                return True
    except FileNotFoundError:
        pass
    return False


def out(result=None, success=True):
    d = {"success": success, "result": result,
         "errors": [] if success else [{"message": "fake failure"}]}
    if isinstance(result, list) and not flagged("nocount") and "alerting" not in path:
        d["result_info"] = {"total_count": len(result) + (5 if flagged("short") else 0)}
    print(json.dumps(d))
    sys.exit(0)


def merged(obj, name):
    try:
        obj.update(json.load(open(F + "/" + name)))
    except FileNotFoundError:
        pass
    return obj


# A request to a hub's hostname, with no sign-in: Access answers.
if u.netloc != "api.cloudflare.com":
    open(F + "/calls", "a").write("UNSIGNED\n")
    if os.path.exists(F + "/open"):
        sys.stdout.write("200 ")
    else:
        sys.stdout.write("302 https://team.cloudflareaccess.com/cdn-cgi/access/login/x")
    sys.exit(0)
if "Bearer SECRET-TOKEN" not in hdr:
    out(success=False)
# "arm" names a call; from that call on, the lines of garbage-armed apply.
if flagged("arm"):
    open(F + "/armed", "w").close()
if os.path.exists(F + "/armed") and flagged("garbage-armed"):
    print("<html>502 Bad Gateway</html>")
    sys.exit(0)
if flagged("garbage"):
    print("<html>502 Bad Gateway</html>")
    sys.exit(0)
if flagged("fail"):
    out(success=False)

sp = F + "/state.json"
s = json.load(open(sp))


def save():
    json.dump(s, open(sp, "w"))


def nid(k):
    s["n"] += 1
    return "%s%04d" % (k, s["n"])


if path == "/accounts/A/cfd_tunnel":
    if method == "GET":
        out([t for t in s["tunnels"] if "name" not in q or t["name"] == q["name"][0] or flagged("anyname")])
    t = {"id": nid("t"), "name": data["name"], "connections": []}
    s["tunnels"].append(t)
    s["cfg"][t["id"]] = {"ingress": []}
    save()
    out(t)
m = re.fullmatch(r"/accounts/A/cfd_tunnel/([^/]+)", path)
if m:
    t = next((t for t in s["tunnels"] if t["id"] == m.group(1)), None)
    if not t:
        out(success=False)
    if method == "GET":
        out(t)
    if method == "DELETE":
        if t["connections"]:
            out(success=False)
        if not flagged("stuck"):
            s["tunnels"].remove(t)
            save()
        out({})
m = re.fullmatch(r"/accounts/A/cfd_tunnel/([^/]+)/token", path)
if m:
    if not any(t["id"] == m.group(1) for t in s["tunnels"]):
        out(success=False)
    out("TUNNEL-SECRET-" + m.group(1))
m = re.fullmatch(r"/accounts/A/cfd_tunnel/([^/]+)/configurations", path)
if m:
    if m.group(1) not in s["cfg"]:
        out(success=False)
    if method == "PUT":
        s["cfg"][m.group(1)] = merged(dict(data["config"]), "tamper-route")
        save()
    out({"config": s["cfg"][m.group(1)]})
if path == "/accounts/A/access/apps":
    if method == "GET":
        out(s["apps"])
    a = dict(data)
    a["id"] = nid("a")
    a["policies"] = []
    s["apps"].append(merged(a, "tamper"))
    save()
    out(a)
m = re.fullmatch(r"/accounts/A/access/apps/([^/]+)(/policies)?", path)
if m:
    a = next((a for a in s["apps"] if a["id"] == m.group(1)), None)
    if not a:
        out(success=False)
    if m.group(2):
        p = dict(data)
        p["id"] = nid("p")
        a["policies"].append(merged(p, "tamper-policy"))
        save()
        out(p)
    if method == "GET":
        out(a)
    if method == "DELETE":
        if not flagged("stuck"):
            s["apps"].remove(a)
            save()
        out({})
if path == "/zones/Z/dns_records":
    if method == "GET":
        out([r for r in s["dns"] if "name" not in q or r["name"] == q["name"][0]])
    r = dict(data)
    r["id"] = nid("d")
    s["dns"].append(merged(r, "tamper-dns"))
    save()
    out(r)
m = re.fullmatch(r"/zones/Z/dns_records/([^/]+)", path)
if m and method == "DELETE":
    if not flagged("stuck"):
        s["dns"] = [r for r in s["dns"] if r["id"] != m.group(1)]
        save()
    out({})
if path == "/accounts/A/alerting/v3/policies":
    out(s["alerts"])
if path == "/user/tokens/verify":
    out({"status": "active"})
out(success=False)
