// Lists every CoreMIDI device, entity and endpoint (online and offline).
// Usage: swift Tools/midi_scan.swift
import CoreMIDI

func string(_ object: MIDIObjectRef, _ property: CFString) -> String {
    var value: Unmanaged<CFString>?
    MIDIObjectGetStringProperty(object, property, &value)
    return (value?.takeRetainedValue() as String?) ?? "-"
}

func integer(_ object: MIDIObjectRef, _ property: CFString) -> Int32 {
    var value: Int32 = 0
    MIDIObjectGetIntegerProperty(object, property, &value)
    return value
}

for deviceIndex in 0..<MIDIGetNumberOfDevices() {
    let device = MIDIGetDevice(deviceIndex)
    print("DEVICE \(string(device, kMIDIPropertyName)) | manufacturer=\(string(device, kMIDIPropertyManufacturer))"
        + " model=\(string(device, kMIDIPropertyModel)) driver=\(string(device, kMIDIPropertyDriverOwner))"
        + " offline=\(integer(device, kMIDIPropertyOffline))")
    for entityIndex in 0..<MIDIDeviceGetNumberOfEntities(device) {
        let entity = MIDIDeviceGetEntity(device, entityIndex)
        for index in 0..<MIDIEntityGetNumberOfSources(entity) {
            let endpoint = MIDIEntityGetSource(entity, index)
            print("   SRC \(string(endpoint, kMIDIPropertyDisplayName)) id=\(integer(endpoint, kMIDIPropertyUniqueID)) offline=\(integer(endpoint, kMIDIPropertyOffline))")
        }
        for index in 0..<MIDIEntityGetNumberOfDestinations(entity) {
            let endpoint = MIDIEntityGetDestination(entity, index)
            print("   DST \(string(endpoint, kMIDIPropertyDisplayName)) id=\(integer(endpoint, kMIDIPropertyUniqueID)) offline=\(integer(endpoint, kMIDIPropertyOffline))")
        }
    }
}
print("online sources: \(MIDIGetNumberOfSources()), online destinations: \(MIDIGetNumberOfDestinations())")
