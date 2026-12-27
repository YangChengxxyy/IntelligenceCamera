import CoreMotion
import Foundation
import Observation

@MainActor
@Observable
final class MotionMonitor {
    #if !targetEnvironment(simulator)
    private let motionManager = CMMotionManager()
    #endif

    var rollDegrees: Double = 0
    var pitchDegrees: Double = 0
    var isSteady: Bool = true

    var isLevel: Bool {
        abs(rollDegrees) <= 1.8
    }

    func start() {
        #if targetEnvironment(simulator)
        isSteady = true
        return
        #else
        guard motionManager.isDeviceMotionAvailable else {
            isSteady = true
            return
        }
        guard !motionManager.isDeviceMotionActive else { return }

        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let roll = motion.attitude.roll * 180.0 / .pi
            let pitch = motion.attitude.pitch * 180.0 / .pi
            self.rollDegrees = roll
            self.pitchDegrees = pitch

            let rot = motion.rotationRate
            let rotMagnitude = sqrt(rot.x * rot.x + rot.y * rot.y + rot.z * rot.z)
            let acc = motion.userAcceleration
            let accMagnitude = sqrt(acc.x * acc.x + acc.y * acc.y + acc.z * acc.z)
            self.isSteady = (rotMagnitude < 0.35) && (accMagnitude < 0.12)
        }
        #endif
    }

    func stop() {
        #if !targetEnvironment(simulator)
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
        #endif
    }
}
