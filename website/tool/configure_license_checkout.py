import os
import re
from pathlib import Path
from urllib.parse import urlsplit

page = Path(__file__).resolve().parent.parent / "content/license.md"
start = "<!-- LICENSE_CHECKOUT_LINKS_START -->"
end = "<!-- LICENSE_CHECKOUT_LINKS_END -->"
url = os.environ.get("ZESTAGE_LICENSE_CHECKOUT_URL", "").strip().rstrip("/")

if url:
    parsed = urlsplit(url)
    if (
        parsed.scheme != "https" or not parsed.hostname or parsed.username
        or parsed.password or parsed.path or parsed.query or parsed.fragment
        or parsed.port not in (None, 443)
        or not re.fullmatch(r"https://[A-Za-z0-9.-]+(?::443)?", url)
    ):
        raise ValueError("ZESTAGE_LICENSE_CHECKOUT_URL must be a public HTTPS origin.")
    links = (
        f"[Buy Church License — ₦3,900 NGN]({url}/buy/church)  \n"
        f"[Buy Multi-Campus License — from ₦3,900 NGN]({url}/buy/multi_campus)  \n"
        f"[Buy Supporter License — ₦1,500 NGN]({url}/buy/supporter)"
    )
else:
    links = "Online checkout is being prepared."

source = page.read_text(encoding="utf-8")
before, remainder = source.split(start, 1)
_, after = remainder.split(end, 1)
page.write_text(f"{before}{start}\n{links}\n{end}{after}", encoding="utf-8", newline="\n")
