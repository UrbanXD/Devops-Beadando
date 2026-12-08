#!/usr/bin/env python3
"""Write and validate immutable image references in GitOps Helm values."""

from __future__ import annotations

import argparse
import re
from pathlib import Path

REPO_DIR = Path(__file__).resolve().parents[1]
VALUES_DIR = REPO_DIR / "deploy" / "helm" / "converter"
ENVIRONMENTS = ("development", "staging")
DIGEST_PATTERN = re.compile(r"^sha256:[0-9a-f]{64}$")
SHA_PATTERN = re.compile(r"^[0-9a-f]{40}$")
REPOSITORY_PATTERN = re.compile(r"^ghcr\.io/[a-z0-9_.-]+/[a-z0-9_.-]+/[a-z0-9_.-]+$")


def values_path(environment: str) -> Path:
    if environment not in ENVIRONMENTS:
        raise SystemExit(f"Ismeretlen környezet: {environment}")
    return VALUES_DIR / f"values-gitops-{environment}.yaml"


def render_values(
    environment: str,
    images: dict[str, dict[str, str]],
) -> str:
    lines = [f"environment: {environment}", "", "image:"]
    for name in ("backend", "frontend"):
        image = images[name]
        lines.extend(
            (
                f"  {name}:",
                f"    repository: {image['repository']}",
                f"    tag: {image['tag']}",
                f"    digest: {image['digest']}",
                "    pullPolicy: IfNotPresent",
            )
        )
    return "\n".join(lines) + "\n"


def read_values(environment: str) -> dict[str, dict[str, str]]:
    path = values_path(environment)
    text = path.read_text(encoding="utf-8")
    result: dict[str, dict[str, str]] = {}
    for name in ("backend", "frontend"):
        section = re.search(
            rf"(?ms)^  {name}:\n(?P<body>(?:^    [^\n]*\n)+)", text
        )
        if section is None:
            raise SystemExit(f"Hiányzik az image.{name} szakasz: {path}")
        fields = dict(
            re.findall(r"(?m)^    (repository|tag|digest): (.+)$", section["body"])
        )
        for field in ("repository", "tag", "digest"):
            if field not in fields:
                raise SystemExit(f"Hiányzik az image.{name}.{field} értéke: {path}")
        if not REPOSITORY_PATTERN.fullmatch(fields["repository"]):
            raise SystemExit(f"Érvénytelen image repository: {fields['repository']}")
        if not DIGEST_PATTERN.fullmatch(fields["digest"]):
            raise SystemExit(f"Érvénytelen image digest: {fields['digest']}")
        result[name] = fields
    return result


def write_values(environment: str, images: dict[str, dict[str, str]]) -> None:
    values_path(environment).write_text(
        render_values(environment, images), encoding="utf-8"
    )


def command_set(args: argparse.Namespace) -> None:
    if not SHA_PATTERN.fullmatch(args.source_sha):
        raise SystemExit("A source commit SHA 40 hexadecimális karakter legyen.")
    if not args.image_root.startswith("ghcr.io/"):
        raise SystemExit("Az image repository gyökere ghcr.io címmel kezdődjön.")
    images = {
        "backend": {
            "repository": f"{args.image_root.rstrip('/')}/backend",
            "tag": f"sha-{args.source_sha}",
            "digest": args.backend_digest,
        },
        "frontend": {
            "repository": f"{args.image_root.rstrip('/')}/frontend",
            "tag": f"sha-{args.source_sha}",
            "digest": args.frontend_digest,
        },
    }
    for image in images.values():
        if not REPOSITORY_PATTERN.fullmatch(image["repository"]):
            raise SystemExit(f"Érvénytelen image repository: {image['repository']}")
        if not DIGEST_PATTERN.fullmatch(image["digest"]):
            raise SystemExit(f"Érvénytelen image digest: {image['digest']}")
    write_values(args.environment, images)


def command_promote(args: argparse.Namespace) -> None:
    if args.source == args.target:
        raise SystemExit("A forrás- és célkörnyezet különbözzön.")
    images = read_values(args.source)
    write_values(args.target, images)


def command_check(args: argparse.Namespace) -> None:
    read_values(args.environment)
    print(f"Érvényes, digesttel rögzített image-ek: {args.environment}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True)

    set_parser = commands.add_parser("set", help="image digestek beírása")
    set_parser.add_argument("environment", choices=ENVIRONMENTS)
    set_parser.add_argument("image_root")
    set_parser.add_argument("source_sha")
    set_parser.add_argument("backend_digest")
    set_parser.add_argument("frontend_digest")
    set_parser.set_defaults(func=command_set)

    promote_parser = commands.add_parser("promote", help="azonos image-ek átvétele")
    promote_parser.add_argument("source", choices=ENVIRONMENTS)
    promote_parser.add_argument("target", choices=ENVIRONMENTS)
    promote_parser.set_defaults(func=command_promote)

    check_parser = commands.add_parser("check", help="digestek ellenőrzése")
    check_parser.add_argument("environment", choices=ENVIRONMENTS)
    check_parser.set_defaults(func=command_check)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
