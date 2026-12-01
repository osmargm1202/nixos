import subprocess
import time


def sleep_offset():
    # BOOTTIME includes time spent suspended. MONOTONIC does not.
    return time.clock_gettime(time.CLOCK_BOOTTIME) - time.monotonic()


def connected_outputs():
    result = subprocess.run(
        ["xrandr", "--query"], check=True, capture_output=True, text=True, timeout=10
    )
    return tuple(
        fields[0]
        for line in result.stdout.splitlines()
        if len(fields := line.split()) > 1 and fields[1] == "connected"
    )


def main():
    previous = ()
    before = sleep_offset()
    restore = False
    while True:
        now = sleep_offset()
        if now - before > 0.25:
            print("Resumed from sleep; restoring the display layout", flush=True)
            # NVIDIA completes its resume actions after userspace is thawed.
            time.sleep(2)
            restore = True
        before = now

        try:
            if restore:
                subprocess.run(["xset", "dpms", "force", "on"], timeout=5)
            outputs = connected_outputs()
            if outputs and (restore or outputs != previous):
                command = ["autorandr", "--change", "--match-edid"]
                if restore:
                    command.append("--force")
                subprocess.run(command, check=True, timeout=15)
                restore = False
            previous = outputs
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
            print(error, flush=True)

        time.sleep(5)


if __name__ == "__main__":
    main()
