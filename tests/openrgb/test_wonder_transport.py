from pathlib import Path
import sys
import unittest
from unittest.mock import patch


OPENRGB = Path(__file__).resolve().parents[2] / "nixos/openrgb"
sys.path.insert(0, str(OPENRGB))

from wonder import (
    COMMAND_SETTLE, HID_GET_FEATURE, HID_SET_FEATURE, PACKET_SETTLE,
    Wonder, active_graphical_user, pixels_for,
)
from wonder_layout import KEYS, LED_COUNT


class WonderTransportTests(unittest.TestCase):
    def setUp(self):
        with patch("wonder.os.open", return_value=10), patch("wonder.fcntl.flock"):
            self.keyboard = Wonder(Path("/dev/hidraw3"))
        self.keyboard.live_confirmed = True
        self.frame = pixels_for("#132456", 0)

    def test_commit_waits_after_all_eight_rgb_reports(self):
        events = []
        command = None

        def ioctl(_fd, request, report):
            nonlocal command
            if request == HID_SET_FEATURE:
                events.append(("send", report[1:]))
                if report[1] == 4:
                    command = report[2]
            elif request == HID_GET_FEATURE:
                events.append(("ack", command))
                report[1:5] = bytes((4, command, 0, 1))

        with (
            patch("wonder.fcntl.ioctl", side_effect=ioctl),
            patch("wonder.time.sleep", side_effect=lambda seconds: events.append(("wait", seconds))),
        ):
            self.keyboard.live(self.frame)

        self.assertEqual(events[0], ("wait", COMMAND_SETTLE))
        reports = [payload for event, payload in events if event == "send"]
        self.assertEqual(reports[0][:9], bytes((4, 0x20, 0, 0, 0, 0, 0, 0, 8)))
        data = b"".join(reports[1:-1])
        self.assertEqual(len(data), LED_COUNT * 4)
        self.assertEqual(data[::4], bytes([key[1] for key in KEYS]).ljust(LED_COUNT, b"\0"))
        self.assertEqual(data[:4], bytes((1, 0x13, 0x24, 0x56)))
        self.assertEqual(data[len(KEYS) * 4:], bytes((LED_COUNT - len(KEYS)) * 4))
        self.assertEqual(events[3:6], [("ack", 0x20), ("wait", COMMAND_SETTLE), ("send", reports[1])])
        self.assertEqual(reports[-1][:2], bytes((4, 0x02)))
        self.assertEqual(events[-5:-1], [
            ("wait", PACKET_SETTLE), ("wait", COMMAND_SETTLE),
            ("send", reports[-1]), ("wait", COMMAND_SETTLE),
        ])

    def test_failed_data_report_reports_its_position_without_committing(self):
        with (
            patch.object(self.keyboard, "command") as command,
            patch.object(self.keyboard, "send", side_effect=[None, BrokenPipeError("stalled")]),
            patch("wonder.time.sleep"),
        ):
            with self.assertRaisesRegex(OSError, "RGB frame data report 2"):
                self.keyboard.live(self.frame)
        command.assert_called_once_with(0x20, 8)

    def test_busy_device_closes_the_descriptor(self):
        with (
            patch("wonder.os.open", return_value=10),
            patch("wonder.fcntl.flock", side_effect=BlockingIOError),
            patch("wonder.os.close") as close,
        ):
            with self.assertRaises(BlockingIOError):
                Wonder(Path("/dev/hidraw3"))
        close.assert_called_once_with(10)

    def test_seat_distinguishes_desktop_greeter_and_tty(self):
        for kind, session_class, expected in (
            ("wayland", "user", "osmarg"),
            ("x11", "greeter", ""),
            ("tty", "user", ""),
        ):
            with self.subTest(kind=kind, session_class=session_class):
                properties = f"Type={kind}\nClass={session_class}\nName=osmarg\n"
                with patch("wonder.run", side_effect=["3\n", properties]):
                    self.assertEqual(active_graphical_user("loginctl"), expected)

    def test_seat_with_no_session_is_a_console(self):
        with patch("wonder.run", return_value=""):
            self.assertEqual(active_graphical_user("loginctl"), "")


if __name__ == "__main__":
    unittest.main()
