import Foundation
import AVFoundation

enum MicrophonePermission:String,CaseIterable,Sendable {
    case notRequested="Not requested",allowed="Allowed",denied="Not allowed",restricted="Restricted by this Mac"
    static var current:MicrophonePermission {
        switch AVCaptureDevice.authorizationStatus(for:.audio){case .authorized:return .allowed;case .denied:return .denied;case .restricted:return .restricted;default:return .notRequested}
    }
    static func request(_ completion:@escaping @Sendable (Bool)->Void){AVCaptureDevice.requestAccess(for:.audio,completionHandler:completion)}
}
