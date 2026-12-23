"""Publish Passby Link on the Pi's built-in BlueZ adapter."""
import argparse
import asyncio
import hashlib
import hmac
import json
import time
from pathlib import Path
from urllib.request import urlopen

from dbus_next import BusType, DBusError, PropertyAccess
from dbus_next.aio import MessageBus
from dbus_next.service import ServiceInterface, dbus_property, method

ROOT = "/passby"
SERVICE = ROOT + "/service0"
AD = "/advertisement0"
UUID = "66256ffd-679a-4727-b795-62fe8d73419d"
INFO = "fcbfe2af-d9ca-41f2-8cee-c9aae9998888"
PROOF = "d63e1ebe-c4f6-4fb4-8d84-cac8cf96d541"
readonly = dbus_property(access=PropertyAccess.READ)


class Advertisement(ServiceInterface):
    def __init__(self, store):
        super().__init__("org.bluez.LEAdvertisement1")
        self.store = store

    @readonly
    def Type(self) -> 's':
        return "peripheral"

    @readonly
    def ServiceUUIDs(self) -> 'as':
        return [UUID]

    @readonly
    def LocalName(self) -> 's':
        return "PB " + self.store.upper()

    @method()
    def Release(self):
        pass


class StoreService(ServiceInterface):
    def __init__(self):
        super().__init__("org.bluez.GattService1")

    @readonly
    def UUID(self) -> 's':
        return UUID

    @readonly
    def Primary(self) -> 'b':
        return True


class Characteristic(ServiceInterface):
    def __init__(self, uuid, info, secret):
        super().__init__("org.bluez.GattCharacteristic1")
        self.uuid = uuid
        self.info = info
        self.key = bytes.fromhex(secret)
        self.proofs = {}

    @readonly
    def UUID(self) -> 's':
        return self.uuid

    @readonly
    def Service(self) -> 'o':
        return SERVICE

    @readonly
    def Flags(self) -> 'as':
        return ["read", "write"] if self.uuid == PROOF else ["read"]

    @method()
    def WriteValue(self, value: 'ay', options: 'a{sv}'):
        if self.uuid != PROOF or "device" not in options:
            raise DBusError("org.bluez.Error.NotPermitted", "Proof characteristic required")
        if len(value) != 16 or ("offset" in options and options["offset"].value != 0):
            raise DBusError("org.bluez.Error.InvalidValueLength", "Expected one 16-byte nonce")
        now = time.monotonic()
        self.proofs = {k: v for k, v in self.proofs.items() if v[0] > now}
        message = f"passby-link/v1|{self.info['store']}|{value.hex()}".encode()
        proof = hmac.new(self.key, message, hashlib.sha256).hexdigest().encode()
        self.proofs[options["device"].value] = (now + 120, proof)

    @method()
    def ReadValue(self, options: 'a{sv}') -> 'ay':
        if self.uuid == INFO:
            data = json.dumps(self.info, separators=(",", ":")).encode()
        else:
            device = options.get("device")
            entry = self.proofs.get(device.value) if device else None
            if not entry or entry[0] <= time.monotonic():
                raise DBusError("org.bluez.Error.NotPermitted", "Fresh nonce required")
            data = entry[1]
        offset = options["offset"].value if "offset" in options else 0
        if offset > len(data):
            raise DBusError("org.bluez.Error.InvalidOffset", "Offset exceeds value")
        return data[offset:]


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--store", default="kavak")
    args = parser.parse_args()
    catalog = json.loads((Path(__file__).resolve().parents[1] / "shared/catalog.json").read_text())
    store = next((s for s in catalog["stores"] if s["id"] == args.store), None)
    if not store:
        parser.error("Mağaza katalogda bulunamadı.")
    with urlopen("http://127.0.0.1:8787/api/link-secret", timeout=3) as response:
        config = json.load(response)
    if not config["lan"]:
        raise SystemExit("Wi-Fi bağlantısını kontrol edin.")
    url = f"http://{config['lan']}:{config['port']}"
    info = dict(v=1, store=args.store, name=store["name"], url=url)
    bus = await MessageBus(bus_type=BusType.SYSTEM).connect()
    bus.export(SERVICE, StoreService())
    for index, uuid in enumerate([INFO, PROOF]):
        bus.export(f"{SERVICE}/char{index}", Characteristic(uuid, info, config["secret"]))
    bus.export(AD, Advertisement(args.store))
    path = "/org/bluez/hci0"
    adapter = bus.get_proxy_object("org.bluez", path, await bus.introspect("org.bluez", path))
    await adapter.get_interface("org.bluez.GattManager1").call_register_application(ROOT, {})
    await adapter.get_interface("org.bluez.LEAdvertisingManager1").call_register_advertisement(AD, {})
    tv_url = url if args.store == catalog["stores"][0]["id"] else f"{url}/?store={args.store}&view=tv"
    print(f"Bluetooth yayında. TV adresi: {tv_url}", flush=True)
    await bus.wait_for_disconnect()


if __name__ == "__main__":
    asyncio.run(main())
