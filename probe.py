import re, urllib.request, urllib.error, http.cookiejar
cj = http.cookiejar.CookieJar()
op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj))
UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36"
def get(u, accept="text/html,application/json"):
    try:
        with op.open(urllib.request.Request(u, headers={"User-Agent": UA, "Accept": accept, "Accept-Language": "it-IT"}), timeout=25) as r:
            return r.status, r.url, r.headers.get("Content-Type"), r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, u, e.headers.get("Content-Type"), e.read().decode("utf-8", "replace")
    except Exception as e:
        return -1, u, None, repr(e)
def txt(b):
    b = re.sub(r"(?is)<(script|style).*?</\1>", " ", b); b = re.sub(r"<[^>]+>", " ", b); return re.sub(r"\s+", " ", b)
out = []
for u in [
  "https://www.mondialrelay.it/ricerca-collo/?numeroExpedition=12345678&codePostal=20100",
  "https://www.mondialrelay.fr/suivi-de-colis/?numeroExpedition=12345678&codePostal=75001",
  "https://www.mondialrelay.it/ricerca-collo/",
]:
    c, f, ct, b = get(u)
    out.append(f"=== {u}\nHTTP {c} FINAL {f} {ct} {len(b)}B")
    for m in sorted(set(re.findall(r"""(?:src|href|action|data-[a-z-]+)=["']([^"']*(?:api|suivi|tracking|ricerca|trace|colis|Expedition)[^"']*)["']""", b, re.I)))[:30]:
        out.append("ref: " + m)
    for m in re.finditer(r".{0,120}(fetch\(|\$\.ajax|axios|/api/|apiUrl|endpoint|recaptcha|turnstile|cf-chl|captcha).{0,160}", b, re.I):
        out.append("js: " + m.group(0).replace("\n"," "))
        if len(out) > 120: break
    t = txt(b); i = t.lower().find("12345678")
    out.append("text: " + t[max(0,i-600):i+900] if i>=0 else "text: " + t[:1200])
open("result.txt","w").write("\n".join(out)); print("\n".join(out))
