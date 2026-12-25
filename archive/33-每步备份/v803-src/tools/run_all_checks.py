#!/usr/bin/env python3
"""Run every available check for the PLF110 144Hz module:

  1. regenerate the host-test shim headers
  2. build the module against the device ABI        (prepare_headers + build)
  3. ABI self-check of the produced .ko             (vermagic/CRC/KCFI/canary)
  4. host logic test of the real module source      (tests/run_tests.py)

Usage: python tools/run_all_checks.py
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def step(title, argv):
    print(f'\n########## {title} ##########')
    r = subprocess.run(argv)
    ok = r.returncode == 0
    print(f'########## {title}: {"OK" if ok else "FAILED"} ##########')
    return ok


def main():
    steps = [
        ('headers', [sys.executable,
                     os.path.join(ROOT, 'tools', 'prepare_headers.py')]),
        ('build', [sys.executable,
                   os.path.join(ROOT, 'tools', 'build_module.py')]),
        ('verify .ko', [sys.executable,
                        os.path.join(ROOT, 'tools', 'verify_ko.py')]),
        ('host logic test', [sys.executable,
                             os.path.join(ROOT, 'tests', 'run_tests.py')]),
    ]
    results = []
    for title, argv in steps:
        if not step(title, argv):
            results.append(title)
    print('\n================ summary ================')
    for title, _ in steps:
        print(f'  {"PASS" if title not in results else "FAIL"}  {title}')
    return 1 if results else 0


if __name__ == '__main__':
    sys.exit(main())
