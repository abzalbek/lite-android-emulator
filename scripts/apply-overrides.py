#!/usr/bin/env python3
"""Merge config/avd-overrides.ini into an AVD's config.ini.

Usage: apply-overrides.py <avd config.ini> <overrides.ini>
Keys in overrides replace existing ones; value "!remove" deletes the key.
"""
import sys


def parse(path):
    out = {}
    with open(path) as f:
        for line in f:
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


def main():
    cfg_path, ovr_path = sys.argv[1], sys.argv[2]
    cfg = parse(cfg_path)
    for k, v in parse(ovr_path).items():
        if v == "!remove":
            cfg.pop(k, None)
        else:
            cfg[k] = v
    with open(cfg_path, "w") as f:
        for k in sorted(cfg):
            f.write(f"{k}={cfg[k]}\n")
    print(f"applied {ovr_path} -> {cfg_path}")


if __name__ == "__main__":
    main()
