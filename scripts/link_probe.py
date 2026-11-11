"""Plays an Evil Pet Studio VST3 instance against the running app over EVIL PET Link.

    python3 scripts/link_probe.py check     subscribe, then exercise app-only commands and a set
    python3 scripts/link_probe.py watch     subscribe and print every message for 5 s

`check` sends /evp/set position 77: run it against an app on the virtual EVIL PET
(scripts/e2e_link.sh does that), never against the real hardware. Exit code 0 = all checks passed.
"""
import socket
import struct
import sys
import time

APP = ("127.0.0.1", 47600)
PORT = 47632  # the last instance port, so a real plug-in keeps the first ones


def pad(data):
    return data + b"\0" * ((4 - len(data) % 4) % 4)


def osc(address, *args):
    tags, body = ",", b""
    for arg in args:
        if isinstance(arg, int):
            tags, body = tags + "i", body + struct.pack(">i", arg)
        else:
            tags, body = tags + "s", body + pad(arg.encode() + b"\0")
    return pad(address.encode() + b"\0") + pad(tags.encode() + b"\0") + body


def parse(data):
    def string(offset):
        end = data.index(b"\0", offset)
        return data[offset:end].decode(), offset + ((end - offset) // 4 + 1) * 4

    address, offset = string(0)
    tags, offset = string(offset)
    args = []
    for tag in tags[1:]:
        if tag == "i":
            args.append(struct.unpack(">i", data[offset:offset + 4])[0]); offset += 4
        elif tag == "f":
            args.append(round(struct.unpack(">f", data[offset:offset + 4])[0], 3)); offset += 4
        elif tag == "s":
            value, offset = string(offset); args.append(value)
        elif tag == "b":
            size = struct.unpack(">i", data[offset:offset + 4])[0]
            args.append(data[offset + 4:offset + 4 + size]); offset += 4 + size + (4 - size % 4) % 4
    return address, args


class Probe:
    def __init__(self):
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("127.0.0.1", PORT))
        self.sock.settimeout(0.05)

    def send(self, address, *args):
        self.sock.sendto(osc(address, PORT, *args), APP)

    def collect(self, seconds):
        messages, deadline = [], time.time() + seconds
        while time.time() < deadline:
            try:
                messages.append(parse(self.sock.recv(4096)))
            except socket.timeout:
                pass
        return messages


def latest(messages, address, key=None):
    """The newest message at `address` (whose first argument is `key`, if given)."""
    for found, args in reversed(messages):
        if found == address and (key is None or args[0] == key):
            return args
    return None


def check():
    probe, failures = Probe(), []

    def expect(label, ok):
        print(("PASS " if ok else "FAIL ") + label)
        if not ok:
            failures.append(label)

    probe.send("/evp/discover")
    state = probe.collect(1.0)
    expect("hello arrives first", bool(state) and state[0][0] == "/evp/hello")
    expect("all parameters", sum(1 for a, _ in state if a == "/evp/param") >= 39)
    expect("12 knobs", len({args[0] for a, args in state if a == "/evp/knob"}) == 12)
    expect("3 keys", len({args[0] for a, args in state if a == "/evp/keystate"}) == 3)
    oled = latest(state, "/evp/oled")
    expect("1024-byte OLED frame", oled is not None and len(oled[0]) == 1024)
    expect("card line", latest(state, "/evp/card") is not None)
    panel = latest(state, "/evp/panel")
    print("     panel:", panel and panel[:6], "card:", latest(state, "/evp/card"))

    shift_before = panel[1]
    probe.send("/evp/key", "shift", 1)
    after = probe.collect(0.4)
    expect("SHIFT toggles the app's latch", (latest(after, "/evp/panel") or [0, shift_before])[1] != shift_before)
    knob0 = latest(after, "/evp/knob", 0)
    expect("SHIFT flips knob 0 to the other layer", knob0 is not None and knob0[1] == ("spread" if shift_before == 0 else "position"))
    probe.send("/evp/key", "shift", 1)

    probe.send("/evp/lfo", 2)
    expect("LFO SELECT reaches the app", (latest(probe.collect(0.4), "/evp/panel") or [0, 0, 0])[2] == 2)
    probe.send("/evp/lfo", 1)

    probe.send("/evp/oledmode")
    expect("OLED mode click redraws the screen", latest(probe.collect(0.4), "/evp/oled") is not None)
    probe.send("/evp/oledmode"); probe.send("/evp/oledmode")

    probe.send("/evp/set", "position", 77)
    after = probe.collect(0.4)
    expect("set reaches the controller (value + origin app)", latest(after, "/evp/param", "position") == ["position", 77, "app"])
    expect("…and the knob follows", (latest(after, "/evp/knob", 0) or [0, 0, 0, -1])[3] == 77)

    probe.send("/evp/set", "position", 999)
    expect("out-of-range set is refused", latest(probe.collect(0.3), "/evp/param", "position") is None)

    expect("heartbeat keeps coming", latest(probe.collect(1.2), "/evp/hello") is not None)
    probe.send("/evp/leave")
    expect("leave stops the stream", not [m for m in probe.collect(1.5) if m[0] == "/evp/hello"])
    print("OK" if not failures else f"{len(failures)} FAILED")
    return 0 if not failures else 1


def watch():
    probe = Probe()
    probe.send("/evp/discover")
    for address, args in probe.collect(5.0):
        print(address, [a if not isinstance(a, bytes) else f"<{len(a)} bytes>" for a in args])
    probe.send("/evp/leave")
    return 0


if __name__ == "__main__":
    sys.exit({"check": check, "watch": watch}[sys.argv[1] if len(sys.argv) > 1 else "check"]())
