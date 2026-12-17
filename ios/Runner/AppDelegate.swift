import Flutter
import UIKit
import FirebaseCore
import FirebaseMessaging

@main
@objc class AppDelegate: FlutterAppDelegate {
  private static let screenSecurityChannelName = "com.sirati.app/screen_security"

  private var isScreenSecurityEnabled = false
  private var secureTextField: UITextField?
  private weak var securedWindow: UIWindow?
  private var captureShieldView: UIVisualEffectView?
  private var appSwitcherShieldView: UIVisualEffectView?

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Only configure when GoogleService-Info.plist is bundled. Without it,
    // FirebaseApp.configure() aborts the process (instant close on App Preview).
    if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
      FirebaseApp.configure()
    } else {
      NSLog("[Firebase] GoogleService-Info.plist missing — skipping native configure")
    }

    GeneratedPluginRegistrant.register(with: self)

    let messenger = self.registrar(forPlugin: "SiratiScreenSecurity")?.messenger()
      ?? (window?.rootViewController as? FlutterViewController)?.binaryMessenger
    if let binaryMessenger = messenger {
      let channel = FlutterMethodChannel(
        name: Self.screenSecurityChannelName,
        binaryMessenger: binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(nil)
          return
        }
        DispatchQueue.main.async {
          switch call.method {
          case "enable":
            self.enableScreenSecurity()
            result(nil)
          case "disable":
            self.disableScreenSecurity()
            result(nil)
          default:
            result(FlutterMethodNotImplemented)
          }
        }
      }
    }

    let center = NotificationCenter.default
    center.addObserver(
      self,
      selector: #selector(handleScreenCaptureChanged),
      name: UIScreen.capturedDidChangeNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(handleWillResignActive),
      name: UIApplication.willResignActiveNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(handleDidBecomeActive),
      name: UIApplication.didBecomeActiveNotification,
      object: nil
    )
    center.addObserver(
      self,
      selector: #selector(handleWindowDidBecomeKey),
      name: UIWindow.didBecomeKeyNotification,
      object: nil
    )

    // APNs registration for push notifications (no-op effect without Firebase).
    UNUserNotificationCenter.current().delegate = self
    application.registerForRemoteNotifications()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func activeWindow() -> UIWindow? {
    if #available(iOS 13.0, *) {
      let sceneWindow = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first { $0.isKeyWindow }
      if let sceneWindow = sceneWindow {
        return sceneWindow
      }
    }
    return self.window
  }

  private func isAnyScreenCaptured() -> Bool {
    if #available(iOS 13.0, *) {
      let sceneCaptured = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .contains { $0.screen.isCaptured }
      if sceneCaptured {
        return true
      }
      return activeWindow()?.windowScene?.screen.isCaptured ?? UIScreen.main.isCaptured
    }
    return UIScreen.main.isCaptured
  }

  /// Attaches a non-interactive secure UITextField to host the window's layer
  /// inside iOS's `_UITextLayoutCanvasView` secure canvas layer (compatible
  /// with iOS 15–18). Removes `field` from `targetWindow`'s subviews before
  /// reparenting so UIView and CALayer hierarchies never invert.
  private func attachSecureFieldIfNeeded(to targetWindow: UIWindow) {
    if secureTextField != nil && securedWindow === targetWindow { return }

    let field = UITextField()
    field.isSecureTextEntry = true
    field.isUserInteractionEnabled = false
    field.backgroundColor = .clear
    field.frame = .zero

    targetWindow.addSubview(field)
    field.layoutIfNeeded()

    let secureCanvasLayer = field.subviews
      .first { NSStringFromClass(type(of: $0)).contains("CanvasView") }?
      .layer

    guard let windowSuperlayer = targetWindow.layer.superlayer,
          let secureContainer = secureCanvasLayer else {
      field.removeFromSuperview()
      return
    }

    // Detach from targetWindow's UIView hierarchy before reparenting layers
    // so UIView/CALayer ownership never forms an inverted cycle.
    field.removeFromSuperview()
    windowSuperlayer.addSublayer(field.layer)
    secureContainer.addSublayer(targetWindow.layer)
    secureTextField = field
    securedWindow = targetWindow
  }

  private func enableScreenSecurity() {
    isScreenSecurityEnabled = true
    if let targetWindow = activeWindow() {
      attachSecureFieldIfNeeded(to: targetWindow)
      secureTextField?.isSecureTextEntry = true
    }
    updateCaptureShield()
  }

  private func disableScreenSecurity() {
    isScreenSecurityEnabled = false
    secureTextField?.isSecureTextEntry = false
    removeCaptureShield()
    removeAppSwitcherShield()
  }

  @objc private func handleScreenCaptureChanged() {
    DispatchQueue.main.async { [weak self] in
      self?.updateCaptureShield()
    }
  }

  @objc private func handleWillResignActive() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.isScreenSecurityEnabled,
            let targetWindow = self.activeWindow() else { return }
      self.showAppSwitcherShield(on: targetWindow)
    }
  }

  @objc private func handleDidBecomeActive() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.removeAppSwitcherShield()
      if self.isScreenSecurityEnabled {
        if let targetWindow = self.activeWindow() {
          self.attachSecureFieldIfNeeded(to: targetWindow)
          self.secureTextField?.isSecureTextEntry = true
        }
        self.updateCaptureShield()
      }
    }
  }

  @objc private func handleWindowDidBecomeKey() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.isScreenSecurityEnabled else { return }
      if let targetWindow = self.activeWindow() {
        self.attachSecureFieldIfNeeded(to: targetWindow)
        self.secureTextField?.isSecureTextEntry = true
      }
      self.updateCaptureShield()
    }
  }

  private func makeBlurShield(frame: CGRect) -> UIVisualEffectView {
    let blurStyle: UIBlurEffect.Style
    if #available(iOS 13.0, *) {
      blurStyle = .systemChromeMaterial
    } else {
      blurStyle = .regular
    }
    let shield = UIVisualEffectView(effect: UIBlurEffect(style: blurStyle))
    shield.frame = frame
    shield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    shield.isUserInteractionEnabled = true
    return shield
  }

  private func updateCaptureShield() {
    guard isScreenSecurityEnabled, isAnyScreenCaptured() else {
      removeCaptureShield()
      return
    }
    guard let targetWindow = activeWindow() else { return }

    if let existingShield = captureShieldView {
      existingShield.frame = targetWindow.bounds
      if existingShield.superview !== targetWindow {
        existingShield.removeFromSuperview()
        targetWindow.addSubview(existingShield)
      }
      targetWindow.bringSubviewToFront(existingShield)
      return
    }

    let shield = makeBlurShield(frame: targetWindow.bounds)
    targetWindow.addSubview(shield)
    captureShieldView = shield
  }

  private func removeCaptureShield() {
    captureShieldView?.removeFromSuperview()
    captureShieldView = nil
  }

  private func showAppSwitcherShield(on targetWindow: UIWindow) {
    if let existing = appSwitcherShieldView {
      existing.frame = targetWindow.bounds
      if existing.superview !== targetWindow {
        existing.removeFromSuperview()
        targetWindow.addSubview(existing)
      }
      targetWindow.bringSubviewToFront(existing)
      return
    }
    let shield = makeBlurShield(frame: targetWindow.bounds)
    targetWindow.addSubview(shield)
    appSwitcherShieldView = shield
  }

  private func removeAppSwitcherShield() {
    appSwitcherShieldView?.removeFromSuperview()
    appSwitcherShieldView = nil
  }

  // Forward APNs device token to Firebase when Messaging is available.
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    if FirebaseApp.app() != nil {
      Messaging.messaging().apnsToken = deviceToken
    }
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }
}
