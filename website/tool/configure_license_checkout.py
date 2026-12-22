import os
import re
from pathlib import Path
from urllib.parse import urlsplit

DEFAULT_LIVE_CHECKOUT_URL = "https://zestage-license-checkout.smilezmo101.workers.dev"

page = Path(__file__).resolve().parent.parent / "content/license.md"
start = "<!-- LICENSE_CHECKOUT_LINKS_START -->"
end = "<!-- LICENSE_CHECKOUT_LINKS_END -->"
raw_url = os.environ.get("ZESTAGE_LICENSE_CHECKOUT_URL", "").strip()
url = (raw_url or DEFAULT_LIVE_CHECKOUT_URL).rstrip("/")

if url.lower() == "none":
    links = "Online checkout is being prepared."
else:
    parsed = urlsplit(url)
    if (
        parsed.scheme != "https" or not parsed.hostname or parsed.username
        or parsed.password or parsed.path or parsed.query or parsed.fragment
        or parsed.port not in (None, 443)
        or not re.fullmatch(r"https://[A-Za-z0-9.-]+(?::443)?", url)
    ):
        raise ValueError("ZESTAGE_LICENSE_CHECKOUT_URL must be a public HTTPS origin.")
    links = "\n".join([
        "<Info>",
        "",
        "**Ready to activate Zestage?** Choose your one-time perpetual license below to go straight to secure Paystack checkout:",
        "",
        f"- **[Buy Church / Single Booth License — ₦3,900 NGN →]({url}/buy/church)** — Best for a single church or presentation booth.",
        f"- **[Buy Multi-Campus / Ministry License — from ₦3,900 NGN →]({url}/buy/multi_campus)** — Base campus plus ₦1,500 per additional campus.",
        f"- **[Buy Supporter License — ₦1,500 NGN →]({url}/buy/supporter)** — For individuals supporting Zestage.",
        "",
        f"Or [view all license options on the checkout page →]({url}/license)",
        "",
        "</Info>",
    ])

source = page.read_text(encoding="utf-8")
before, remainder = source.split(start, 1)
_, after = remainder.split(end, 1)
page.write_text(f"{before}{start}\n{links}\n{end}{after}", encoding="utf-8", newline="\n")
