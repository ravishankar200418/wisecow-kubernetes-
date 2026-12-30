#!/usr/bin/env python3
"""Problem Statement 2, Objective 4: Application Health Checker.

Checks whether an application is up by making an HTTP/HTTPS request and
inspecting the status code and response time.

Examples:
    python3 scripts/app_health_checker.py http://localhost:4499/
    python3 scripts/app_health_checker.py https://wisecow.example.com/ --timeout 5
    python3 scripts/app_health_checker.py http://localhost:4499/ --interval 10 --checks 5

Exit code is 0 when the final check is UP and 1 when it is DOWN, so the
script can also be used from cron, CI, or a monitoring wrapper.
"""

from __future__ import annotations

import argparse
import ssl
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime


def check_once(url: str, timeout: float, expected_status: set[int]) -> tuple[bool, str]:
    """Return (is_up, human_readable_detail) for one HTTP check."""
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "wisecow-health-checker/1.0"},
        method="GET",
    )
    started = time.monotonic()

    try:
        # Default TLS verification stays enabled for HTTPS URLs.
        with urllib.request.urlopen(request, timeout=timeout) as response:
            status = response.status
            # Read a small amount so a hanging body does not block the check.
            response.read(512)
    except urllib.error.HTTPError as error:
        # The server responded, but with an error status such as 404 or 500.
        status = error.code
    except (urllib.error.URLError, TimeoutError, ssl.SSLError, OSError) as error:
        elapsed_ms = (time.monotonic() - started) * 1000
        return False, f"no valid HTTP response after {elapsed_ms:.0f} ms ({error})"

    elapsed_ms = (time.monotonic() - started) * 1000
    is_up = status in expected_status
    return is_up, f"HTTP {status} in {elapsed_ms:.0f} ms"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Check application uptime over HTTP/HTTPS.")
    parser.add_argument("url", help="Application URL, for example http://localhost:4499/")
    parser.add_argument("--timeout", type=float, default=5.0, help="Timeout per check in seconds")
    parser.add_argument("--interval", type=float, default=0.0, help="Seconds between repeated checks")
    parser.add_argument("--checks", type=int, default=1, help="Number of checks to perform")
    parser.add_argument(
        "--expected-status",
        default="200",
        help="Comma-separated HTTP status codes treated as UP (default: 200)",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if args.checks < 1:
        print("--checks must be at least 1", file=sys.stderr)
        return 2

    try:
        expected_status = {int(code.strip()) for code in args.expected_status.split(",") if code.strip()}
    except ValueError:
        print("--expected-status must contain only numbers, for example 200,301", file=sys.stderr)
        return 2

    final_is_up = False
    for attempt in range(1, args.checks + 1):
        timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        final_is_up, detail = check_once(args.url, args.timeout, expected_status)
        state = "UP" if final_is_up else "DOWN"
        print(f"[{timestamp}] {state}: {args.url} -> {detail}")

        if attempt < args.checks and args.interval > 0:
            time.sleep(args.interval)

    return 0 if final_is_up else 1


if __name__ == "__main__":
    raise SystemExit(main())
