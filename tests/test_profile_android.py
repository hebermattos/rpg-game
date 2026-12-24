import argparse
import unittest
from unittest.mock import Mock

from tools.profile_android import launch_component, memory_kib, profile, startup_ms, validate_package

PACKAGE = "com.example.game"


class AndroidProfileTest(unittest.TestCase):
    def test_launcher_resolution(self):
        self.assertEqual(f"{PACKAGE}/.Main", launch_component(
            f"priority=0\n{PACKAGE}/.Main", PACKAGE))
        for value in ["No activity found", "com.other/.Main", f"{PACKAGE}/.Main;echo"]:
            with self.assertRaises(ValueError):
                launch_component(value, PACKAGE)

    def test_startup_output(self):
        self.assertEqual(231, startup_ms("Status: ok\nTotalTime: 231\nWaitTime: 255"))
        for value in ["Status: timeout\nTotalTime: 231", "Status: ok\nTotalTime: 0", "Error"]:
            with self.assertRaises(ValueError):
                startup_ms(value)

    def test_pss_formats(self):
        self.assertEqual(12345, memory_kib(" TOTAL PSS: 12345 TOTAL RSS: 23456"))
        self.assertEqual(120, memory_kib("   TOTAL    120  44  12"))
        with self.assertRaises(ValueError):
            memory_kib("No process found")

    def test_startup_profile(self):
        adb = Mock(side_effect=[f"{PACKAGE}/.Main", "", "Status: ok\nTotalTime: 250",
                                "123", "TOTAL PSS: 1000", "", "Status: ok\nTotalTime: 350",
                                "456", "TOTAL PSS: 2000", "Test device", "17"])
        result = profile(adb, PACKAGE, "startup", 2, 0, 0, lambda _: None)
        self.assertEqual(300, result["median_launch_ms"])
        self.assertEqual(1500, result["median_pss_kib"])
        self.assertEqual(2000, result["peak_sample_pss_kib"])
        self.assertEqual(2, sum(call.args == ("shell", "am", "force-stop", PACKAGE)
                                for call in adb.call_args_list))

    def test_running_profile_does_not_restart(self):
        adb = Mock(side_effect=["123", "TOTAL PSS: 1000", "Test device", "17"])
        result = profile(adb, PACKAGE, "sample", 1, 0, 0)
        self.assertNotIn("launch_ms", result)
        self.assertFalse(any("force-stop" in call.args for call in adb.call_args_list))

    def test_no_or_multiple_processes(self):
        for pids in ["", "123 456", "bad"]:
            with self.assertRaises(ValueError):
                profile(Mock(return_value=pids), PACKAGE, "sample", 1, 0, 0)

    def test_package_validation(self):
        self.assertEqual(PACKAGE, validate_package(PACKAGE))
        with self.assertRaises(argparse.ArgumentTypeError):
            validate_package("com.example;echo")
