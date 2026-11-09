#!/usr/bin/env python3
"""
Entry point for Acornsoft BBC Model B Disc Elite (1984) on macOS.
"""

import os
import sys

from elite.game import EliteGame


def main() -> None:
    base_dir = os.path.dirname(os.path.abspath(__file__))
    game = EliteGame(base_dir=base_dir)
    game.run()


if __name__ == "__main__":
    main()
