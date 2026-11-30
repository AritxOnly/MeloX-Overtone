"""Run the shared catalog and playback routing logic without live providers."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MusicSourceRoutingTests(unittest.TestCase):
    def test_search_and_playback_fallback(self):
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "music-source-routing"
            subprocess.run([
                "swiftc", "MeloXShared/MusicSources/MusicSourceOrder.swift",
                "MeloXShared/MusicSources/MusicPlaybackRoute.swift",
                "Tests/MusicSources/MusicSourceRoutingChecks.swift", "-o", binary,
            ], cwd=ROOT, check=True)
            subprocess.run([binary], check=True)
