import Foundation
import Network
import RokidKit
import simd

// Rokid Max IMU -> OpenTrack-compatible local UDP -> Godot camera.
let connection = NWConnection(host: "127.0.0.1", port: 4242, using: .udp)
connection.start(queue: DispatchQueue.global(qos: .userInteractive))

let filter = OrientationFilter()
var calibrated = false
var lastSend = 0.0
let imu = RokidIMU { sample in
    filter.update(sample)
    guard calibrated else { return }
    let now = ProcessInfo.processInfo.systemUptime
    guard now - lastSend >= 1.0 / 60.0 else { return }
    lastSend = now

    let pose = filter.relativeOrientation
    let forward = pose.act(SIMD3<Float>(0, 0, -1))
    let yaw = Double(filter.yawDegrees)
    let pitch = Double(asin(max(-1, min(1, forward.y))) * 180 / .pi)
    let roll = Double(pose.imag.z * 2 * 180 / .pi)
    var packet = Data(capacity: 48)
    for angle in [0.0, 0.0, 0.0, yaw, pitch, roll] {
        var bits = angle.bitPattern.littleEndian
        withUnsafeBytes(of: &bits) { packet.append(contentsOf: $0) }
    }
    connection.send(content: packet, completion: .contentProcessed { error in
        if let error { fputs("Rokid UDP: \(error)\n", stderr) }
    })
}

do {
    try imu.start()
} catch {
    fputs("Rokid IMU: \(error)\n", stderr)
    exit(1)
}

print("Rokid Max: keep glasses still for gyro calibration (~8 seconds).")
DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
    filter.beginCalibration(seconds: 6)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) {
    filter.recenter()
    calibrated = true
    print("Rokid Max: sending head rotation to Godot on 127.0.0.1:4242")
}
CFRunLoopRun()
