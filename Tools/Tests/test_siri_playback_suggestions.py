"""Check the Siri media container as it is encoded by Xcode."""

from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
MODEL = ROOT / "MeloX/Core/Playback/Session/Base.lproj/PlaybackSuggestions.intentdefinition"


class PlaybackSuggestionTests(unittest.TestCase):
    def test_compiled_play_media_container(self):
        with tempfile.TemporaryDirectory() as output:
            subprocess.run([
                "xcrun", "intentbuilderc", "compile", "-input", MODEL, "-output", output,
            ], check=True)
            definition = plistlib.loads((Path(output) / MODEL.name).read_bytes())

        intent = next(item for item in definition["INIntents"] if item["INIntentName"] == "PlayMedia")
        self.assertIn("mediaContainer", intent["INIntentParameterCombinations"])
        container = next(parameter for parameter in intent["INIntentParameters"]
                         if parameter["INIntentParameterName"] == "mediaContainer")
        # An unrecognized type silently compiles to String.
        self.assertEqual(container["INIntentParameterType"], "Object")
        self.assertEqual(container["INIntentParameterObjectType"], "MediaItem")
        self.assertEqual(container["INIntentParameterObjectTypeNamespace"], "System")
