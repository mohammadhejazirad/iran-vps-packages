
"""Regenerate executable pins and README one-liners (use --check in CI)."""
import argparse
import hashlib
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
PRODUCTS = ("docker", "php", "composer", "system", "database")
TARGETS = (
    ("Docker Engine + Compose + Buildx", "docker"),
    ("PHP 8.3 + PHP-FPM", "php83"),
    ("PHP 8.4 + PHP-FPM", "php84"),
    ("PHP 8.5 + PHP-FPM", "php85"),
    ("Composer Stable", "composer"),
    ("Composer 2.2 LTS", "composer-lts"),
    ("Nginx", "nginx"),
)


def digest(content):
    return hashlib.sha256(content.encode()).hexdigest()


def replace_section(text, marker, body):
    start, end = f"<!-- BEGIN {marker} -->", f"<!-- END {marker} -->"
    if text.count(start) != 1 or text.count(end) != 1:
        raise ValueError(f"Expected one pair of markers for {marker}")
    return text.split(start, 1)[0] + start + "\n" + body.rstrip() + "\n" + end + text.split(end, 1)[1]


def render_command(checksum, target):
    code = (
        'set -Eeuo pipefail; . /etc/os-release; '
        '[[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; '
        'root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; '
        'if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then '
        'root apt-get -o Acquire::Retries=3 update --error-on=any; '
        'root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; '
        'd=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; '
        'curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 '
        '--max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh '
        '-o "$d/ivps.sh"; '
        f'(cd "$d"; printf "%s  ivps.sh\\n" {checksum} | sha256sum --strict -c -); '
        'root bash "$d/ivps.sh" "$1"'
    )
    return f"bash -c '{code}' -- {target}"


def generated():
    helper = ROOT / "scripts/bootstrap.sh"
    original = helper.read_text()
    paths = {p: ROOT / "scripts/install" / (p + (".py" if p == "database" else ".sh"))
             for p in PRODUCTS}
    pins = "\n".join(f"  [{p}]={digest(paths[p].read_text())}" for p in PRODUCTS)
    text = re.sub(r"(?<=# BEGIN INSTALLER HASHES\n).*(?=# END INSTALLER HASHES)", pins + "\n", original, flags=re.S)
    sha = digest(text)
    readme = ROOT / "README.md"
    fence = chr(96) * 3
    fa = "\n\n".join(f"**{label}**\n\n{fence}bash\n{render_command(sha, key)}\n{fence}" for label, key in TARGETS)
    en = f"{fence}bash\n{render_command(sha, 'docker')}\n{fence}"
    database_doc = ROOT / "docs/fa/databases.md"
    database_commands = "\n\n".join(
        f"**{label}**\n\n{fence}bash\n{render_command(sha, key)}\n{fence}"
        for label, key in (("PostgreSQL 18", "postgresql18"), ("MariaDB 12.3", "mariadb123"))
    )
    return {
        helper: text,
        database_doc: replace_section(database_doc.read_text(), "FA DATABASE QUICK COMMANDS", database_commands),
        readme: replace_section(replace_section(readme.read_text(), "FA QUICK COMMANDS", fa), "EN QUICK COMMANDS", en),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    changed = []
    for path, content in generated().items():
        if path.read_text() != content:
            changed.append(path.relative_to(ROOT))
            if not args.check:
                path.write_text(content)
    if args.check and changed:
        raise SystemExit("Install command pins are stale. Run python3 scripts/update-quickstart.py: " +
                         ", ".join(map(str, changed)))


if __name__ == "__main__":
    main()

