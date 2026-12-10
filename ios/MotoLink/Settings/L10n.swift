import Foundation

/// In-app strings, Thai and English. Switching language takes effect immediately, no restart.
/// To add a language: add a case to AppSettings.Language and a column here.
enum L: String {
    // tabs
    case tabHome, tabMirror, tabSettings
    // home
    case connect, stop, demo, dim, resetTrip, tapToWake, previewHint, waitingFirstFrame
    case setupTitle, scanQR, rescan, step2Title, step3Title, doIt, copyPassword, openWifi, refreshIP
    case notOnWifi, speed, trip, encoder, sending, waitingGPS, hardware, screenOff
    case lockTipTitle, lockTipBody
    // status
    case stIdle, stProbing, stProbingDemo, stWaiting, stHandshake, stStreaming, stStreamingDemo, stFailed
    // mirror
    case mirrorTitle, mirrorBody, mirrorPicture, fitFit, fitFill, flipRotation, mirrorRotateHint
    case mirrorLimitTitle, mirrorLimitBody, mirrorFallback, mirrorFallbackHint, mirrorActive, mirrorInactive
    // settings
    case appearance, appearanceSystem, appearanceDark, appearanceLight, language, languageSystem
    case appColor, dashSection, dashTheme, dashColors, colorBackground, colorText, colorSecondary, colorAccent, colorAlert
    case layout, layoutClassic, layoutBig, layoutMinimal, font, fontStandard, fontRounded, fontMono, fontCondensed
    case unit, clock24, fields, fieldClock, fieldHeading, fieldTrip, fieldMax, fieldBattery
    case speedAlert, speedAlertOff, background, choosePhoto, removePhoto, photoOpacity, safeArea, safeAreaHint
    case connection, bikeWifi, autoConnect, bikeIP, bikeIPPlaceholder, keepScreenOn
    case video, dashFps, dashKbps, mirrorFps, mirrorKbps, keyframe, forceSoftware, videoHint
    case permissions, permCamera, permLocation, permNetwork, allow, openAppSettings
    case help, log, showOnboarding, about, version, sourceCode, credits, license, resetSettings, resetConfirm
    case presets, preview, done
    // onboarding
    case obTagline, obF1, obF2, obF3, obF4, obStart, obPermTitle, obPermBody, obNetDetail, obLocDetail, obCamDetail, obAllowAll, obDone
    // dash picture (drawn on the bike)
    case dashWaitGPS, dashTrip, dashMax, dashBattery
    // misc
    case qrInvalid, qrSaved, passwordCopied, wifiDirectWarn
    // scanner
    case scanTitle, scanHint, scanBrightness, scanZoom, scanFromPhoto, scanPaste, scanPastePlaceholder
    case scanNoCamera, scanNoQRInPhoto, cancel, ok, lnDenied, sampleValues
    // hints and help
    case hintScanFirst, hintJoinWifi, hintProbingLong, hintWaitingLong, hintStreaming, hintDemo
    case helpTitle, helpLink, helpSubtitle, appFontNote, mirrorStep1, mirrorStep2, mirrorStep3
    case q1, a1, q2, a2, q3, a3, q4, a4, q5, a5, q6, a6, q7, a7, q8, a8

    func text(_ lang: AppSettings.Language) -> String {
        let pair = L.table[self] ?? (rawValue, rawValue)
        return Self.isThai(lang) ? pair.0 : pair.1
    }

    static func isThai(_ lang: AppSettings.Language) -> Bool {
        switch lang {
        case .th: return true
        case .en: return false
        case .system: return Locale.preferredLanguages.first?.hasPrefix("th") ?? false
        }
    }

    private static let table: [L: (String, String)] = [
        .tabHome: ("หน้าหลัก", "Home"),
        .tabMirror: ("Mirror", "Mirror"),
        .tabSettings: ("ตั้งค่า", "Settings"),

        .connect: ("เชื่อมต่อจอรถ", "Connect to bike"),
        .stop: ("หยุด", "Stop"),
        .demo: ("โหมดสาธิต (ไม่ต้องมีรถ)", "Demo mode (no bike needed)"),
        .dim: ("หรี่จอ", "Dim screen"),
        .resetTrip: ("รีเซ็ตทริป", "Reset trip"),
        .tapToWake: ("แตะเพื่อเปิดจอ", "Tap to wake"),
        .previewHint: ("ภาพบนจอรถจะแสดงตรงนี้", "The bike screen shows up here"),
        .waitingFirstFrame: ("รอภาพแรก…", "Waiting for the first frame…"),
        .setupTitle: ("ตั้งค่าครั้งแรก", "First-time setup"),
        .scanQR: ("สแกน QR บนจอรถ", "Scan the QR on the bike"),
        .rescan: ("สแกนใหม่", "Rescan"),
        .step2Title: ("ต่อ Wi-Fi รถ", "Join the bike's Wi-Fi"),
        .step3Title: ("กด เชื่อมต่อจอรถ", "Tap Connect to bike"),
        .doIt: ("ทำ", "Do"),
        .copyPassword: ("คัดลอกรหัส Wi-Fi", "Copy Wi-Fi password"),
        .openWifi: ("เปิดหน้า Wi-Fi", "Open Wi-Fi settings"),
        .refreshIP: ("อัปเดต IP", "Refresh IP"),
        .notOnWifi: ("ไม่ได้ต่อ Wi-Fi", "Not on Wi-Fi"),
        .speed: ("ความเร็ว", "Speed"),
        .trip: ("ทริป", "Trip"),
        .encoder: ("Encoder", "Encoder"),
        .sending: ("ส่งภาพ", "Sending"),
        .waitingGPS: ("รอ GPS", "Waiting for GPS"),
        .hardware: ("Hardware", "Hardware"),
        .screenOff: ("จอดับ (CPU)", "Screen off (CPU)"),
        .lockTipTitle: ("ล็อกจอ iPhone ได้", "You can lock your iPhone"),
        .lockTipBody: ("ระหว่างเชื่อมต่อ ล็อกจอได้เลย แอปจะสลับไปใช้ encoder แบบประหยัดแล้วส่งหน้าปัดต่อ แถบสีน้ำเงินด้านบนคือ GPS ที่ทำให้แอปทำงานต่อได้",
                       "Lock the phone while connected. The app switches to a low-power encoder and keeps the dashboard going. The blue indicator is the GPS keeping the app awake."),

        .stIdle: ("ยังไม่เชื่อมต่อ", "Not connected"),
        .stProbing: ("กำลังหาจอรถ…", "Looking for the bike…"),
        .stProbingDemo: ("กำลังเปิดจอจำลอง…", "Starting the demo screen…"),
        .stWaiting: ("จอตอบแล้ว รอจอเชื่อมกลับ…", "Bike answered, waiting for it to connect back…"),
        .stHandshake: ("กำลังจับมือกับจอ…", "Handshaking…"),
        .stStreaming: ("กำลังส่งภาพขึ้นจอรถ", "Streaming to the bike"),
        .stStreamingDemo: ("โหมดสาธิต: ส่งภาพอยู่", "Demo: streaming"),
        .stFailed: ("ผิดพลาด", "Error"),

        .mirrorTitle: ("ส่งทั้งหน้าจอ iPhone ขึ้นจอรถ", "Show your whole iPhone screen on the bike"),
        .mirrorBody: ("เหมาะกับ Google Maps, Apple Maps, Waze แตะปุ่มด้านล่าง เลือก ZScreen แล้วกด Start Broadcast",
                      "Good for Google Maps, Apple Maps or Waze. Tap the button below, pick ZScreen, then Start Broadcast."),
        .mirrorPicture: ("ภาพ", "Picture"),
        .fitFit: ("พอดีจอ", "Fit"),
        .fitFill: ("เต็มจอ (ตัดขอบ)", "Fill (crop)"),
        .flipRotation: ("ภาพแนวนอนกลับหัว ให้สลับทิศ", "Landscape upside down? Flip it"),
        .mirrorRotateHint: ("หมุน iPhone เป็นแนวนอน แผนที่จะเต็มจอรถพอดี เปลี่ยนค่าแล้วต้องเริ่ม Broadcast ใหม่",
                            "Turn the iPhone to landscape for a full-width map. Restart the broadcast after changing these."),
        .mirrorLimitTitle: ("ล็อกจอระหว่าง Mirror", "Locking during Mirror"),
        .mirrorLimitBody: ("iOS หยุดการแชร์จอทุกครั้งที่ล็อกเครื่อง แอปนี้จึงสลับไปส่งหน้าปัดแทนให้อัตโนมัติ ปลดล็อกแล้วกด Broadcast อีกครั้งเพื่อกลับมาเป็น Mirror",
                           "iOS ends screen sharing whenever the phone locks. ZScreen then switches the bike to the dashboard automatically. Unlock and start the broadcast again to go back to Mirror."),
        .mirrorFallback: ("ล็อกจอแล้วสลับเป็นหน้าปัดอัตโนมัติ", "Switch to dashboard when the phone locks"),
        .mirrorFallbackHint: ("ต้องอนุญาตตำแหน่งไว้ แอปจึงทำงานเบื้องหลังได้", "Needs location access so the app can stay awake."),
        .mirrorActive: ("กำลังแชร์หน้าจออยู่", "Screen sharing is on"),
        .mirrorInactive: ("ยังไม่ได้แชร์หน้าจอ", "Not sharing the screen"),

        .appearance: ("ธีมแอป", "App theme"),
        .appearanceSystem: ("ตามระบบ", "System"),
        .appearanceDark: ("มืด", "Dark"),
        .appearanceLight: ("สว่าง", "Light"),
        .language: ("ภาษา", "Language"),
        .languageSystem: ("ตามระบบ", "System"),
        .appColor: ("สีหลักของแอป", "App accent colour"),
        .dashSection: ("หน้าปัดบนจอรถ", "Bike dashboard"),
        .dashTheme: ("ชุดสี", "Colour set"),
        .dashColors: ("สีแต่ละส่วน", "Colours"),
        .colorBackground: ("พื้นหลัง", "Background"),
        .colorText: ("ตัวเลขหลัก", "Main text"),
        .colorSecondary: ("ตัวหนังสือรอง", "Secondary text"),
        .colorAccent: ("สีเน้น", "Accent"),
        .colorAlert: ("สีเตือน", "Alert"),
        .layout: ("รูปแบบ", "Layout"),
        .layoutClassic: ("คลาสสิก", "Classic"),
        .layoutBig: ("ตัวเลขใหญ่", "Big speed"),
        .layoutMinimal: ("มินิมอล", "Minimal"),
        .font: ("ฟอนต์", "Font"),
        .fontStandard: ("มาตรฐาน", "Standard"),
        .fontRounded: ("มน", "Rounded"),
        .fontMono: ("ตัวเลขเท่ากัน", "Monospaced"),
        .fontCondensed: ("แคบ", "Condensed"),
        .unit: ("หน่วยความเร็ว", "Speed unit"),
        .clock24: ("นาฬิกา 24 ชั่วโมง", "24-hour clock"),
        .fields: ("ข้อมูลที่แสดง", "Shown on the dash"),
        .fieldClock: ("นาฬิกา", "Clock"),
        .fieldHeading: ("ทิศ", "Heading"),
        .fieldTrip: ("ระยะทริป", "Trip distance"),
        .fieldMax: ("ความเร็วสูงสุด", "Top speed"),
        .fieldBattery: ("แบต iPhone", "iPhone battery"),
        .speedAlert: ("เตือนความเร็วเกิน", "Speed alert"),
        .speedAlertOff: ("ปิด", "Off"),
        .background: ("รูปพื้นหลัง", "Background photo"),
        .choosePhoto: ("เลือกรูป", "Choose photo"),
        .removePhoto: ("เอารูปออก", "Remove photo"),
        .photoOpacity: ("ความชัดของรูป", "Photo strength"),
        .safeArea: ("เว้นขอบล่าง", "Bottom margin"),
        .safeAreaHint: ("แถบล่างของจอรถมีข้อมูลรถทับอยู่ ปรับให้ตัวเลขไม่โดนบัง", "The bike draws its own strip at the bottom. Raise the margin until nothing is hidden."),
        .connection: ("การเชื่อมต่อ", "Connection"),
        .bikeWifi: ("Wi-Fi รถ", "Bike Wi-Fi"),
        .autoConnect: ("เชื่อมต่อเองเมื่อเปิดแอป", "Connect when the app opens"),
        .bikeIP: ("IP จอรถ", "Bike IP"),
        .bikeIPPlaceholder: ("เว้นว่าง = หาเอง", "Empty = automatic"),
        .keepScreenOn: ("ไม่ให้จอ iPhone ดับเอง", "Keep the iPhone screen on"),
        .video: ("ภาพและความลื่น", "Video"),
        .dashFps: ("หน้าปัด fps", "Dashboard fps"),
        .dashKbps: ("หน้าปัด kbps", "Dashboard kbps"),
        .mirrorFps: ("Mirror fps", "Mirror fps"),
        .mirrorKbps: ("Mirror kbps", "Mirror kbps"),
        .keyframe: ("Keyframe ทุก (วินาที)", "Keyframe every (s)"),
        .forceSoftware: ("ใช้ encoder จอดับตลอด (ทดสอบ)", "Always use the screen-off encoder (test)"),
        .videoHint: ("ภาพแตกให้ลด kbps กระตุกให้เพิ่ม fps ภาพเพี้ยนนานหลังสัญญาณสะดุดให้ตั้ง keyframe เป็น 1",
                     "Blocky picture: lower kbps. Choppy: raise fps. Picture stays broken after a dropout: set keyframe to 1."),
        .permissions: ("สิทธิ์", "Permissions"),
        .permCamera: ("กล้อง (สแกน QR)", "Camera (QR scan)"),
        .permLocation: ("ตำแหน่ง (ความเร็ว, ทำงานตอนล็อกจอ)", "Location (speed, works when locked)"),
        .permNetwork: ("เครือข่ายเฉพาะที่ (คุยกับจอรถ)", "Local network (talks to the bike)"),
        .allow: ("อนุญาต", "Allow"),
        .openAppSettings: ("เปิดการตั้งค่าของแอป", "Open app settings"),
        .help: ("ช่วยเหลือ", "Help"),
        .log: ("Log", "Log"),
        .showOnboarding: ("แสดงหน้าแนะนำอีกครั้ง", "Show the intro again"),
        .about: ("เกี่ยวกับ", "About"),
        .version: ("เวอร์ชัน", "Version"),
        .sourceCode: ("ซอร์สโค้ด", "Source code"),
        .credits: ("ที่มาของโปรโตคอล", "Protocol credits"),
        .license: ("สัญญาอนุญาต", "License"),
        .resetSettings: ("คืนค่าเริ่มต้นทั้งหมด", "Reset all settings"),
        .resetConfirm: ("คืนค่าการตั้งค่าทั้งหมด? Wi-Fi ที่สแกนไว้จะยังอยู่", "Reset every setting? The scanned Wi-Fi stays."),
        .presets: ("ชุดสำเร็จรูป", "Presets"),
        .preview: ("ตัวอย่าง", "Preview"),
        .done: ("เสร็จ", "Done"),

        .obTagline: ("หน้าปัดและแผนที่จาก iPhone ขึ้นจอ Zontes 125X / 150X ผ่าน Wi-Fi ของรถ",
                     "Your iPhone's dashboard and maps on the Zontes 125X / 150X screen, over the bike's Wi-Fi."),
        .obF1: ("หน้าปัด: ความเร็ว นาฬิกา ทิศ ทริป", "Dashboard: speed, clock, heading, trip"),
        .obF2: ("ล็อกจอ iPhone ได้ ภาพยังส่งต่อ", "Lock the iPhone, the dashboard keeps going"),
        .obF3: ("Mirror: เอา Google Maps หรือ Waze ขึ้นจอรถ", "Mirror: Google Maps or Waze on the bike"),
        .obF4: ("ปรับสี ฟอนต์ รูปพื้นหลังได้ทั้งหมด", "Colours, fonts and background are all yours"),
        .obStart: ("เริ่มตั้งค่า", "Get started"),
        .obPermTitle: ("สิทธิ์ที่ต้องใช้", "Permissions"),
        .obPermBody: ("กด อนุญาตทั้งหมด แล้วเลือกอนุญาตทุกกล่องที่ iOS ถาม", "Tap Allow all, then allow each prompt iOS shows."),
        .obNetDetail: ("จำเป็น ใช้คุยกับจอรถ ถ้าไม่อนุญาตจะหาจอไม่เจอ", "Required to reach the bike. Without it the bike can't be found."),
        .obLocDetail: ("ความเร็วบนหน้าปัด และให้ส่งภาพต่อได้ตอนล็อกจอ", "Speed on the dashboard, and keeps streaming while locked."),
        .obCamDetail: ("สแกน QR บนจอรถเพื่อเอาชื่อและรหัส Wi-Fi", "Scan the bike's QR for its Wi-Fi name and password."),
        .obAllowAll: ("อนุญาตทั้งหมด", "Allow all"),
        .obDone: ("เสร็จแล้ว", "Done"),

        .dashWaitGPS: ("รอ GPS", "NO GPS"),
        .dashTrip: ("ทริป", "TRIP"),
        .dashMax: ("สูงสุด", "MAX"),
        .dashBattery: ("แบต", "BAT"),

        .qrInvalid: ("QR นี้ไม่ใช่ QR ของจอรถ", "This is not a bike pairing QR"),
        .qrSaved: ("บันทึก Wi-Fi รถแล้ว", "Bike Wi-Fi saved"),
        .passwordCopied: ("คัดลอกรหัสแล้ว", "Password copied"),
        .scanTitle: ("สแกน QR บนจอรถ", "Scan the bike's QR"),
        .scanHint: ("เล็ง QR ให้อยู่ในกรอบ ถ้าภาพขาวจ้าหรือแสงสะท้อน เลื่อนแสงลง หรือถอยออกแล้วซูมเข้า แตะที่ภาพเพื่อโฟกัส",
                    "Keep the QR inside the frame. If it looks washed out or glares, lower the brightness, or step back and zoom in. Tap to focus."),
        .scanBrightness: ("แสงกล้อง", "Camera brightness"),
        .scanZoom: ("ซูม", "Zoom"),
        .scanFromPhoto: ("จากรูป", "From photo"),
        .scanPaste: ("วางลิงก์", "Paste link"),
        .scanPastePlaceholder: ("ลิงก์จาก QR (มี ssid= และ pwd=)", "Link from the QR (has ssid= and pwd=)"),
        .scanNoCamera: ("ใช้กล้องไม่ได้ เปิดสิทธิ์กล้องในการตั้งค่า หรือใช้ปุ่ม จากรูป / วางลิงก์ แทน",
                        "The camera isn't available. Allow camera access in Settings, or use From photo / Paste link."),
        .scanNoQRInPhoto: ("ไม่เจอ QR ในรูปนี้ ลองครอปให้เห็น QR ชัดๆ", "No QR found in that picture. Try a closer crop."),
        .cancel: ("ยกเลิก", "Cancel"),
        .ok: ("ตกลง", "OK"),
        .lnDenied: ("iOS ไม่ให้แอปคุยกับจอรถ เปิด ตั้งค่า > ZScreen > เครือข่ายเฉพาะที่ แล้วลองใหม่",
                    "iOS is blocking the local network. Turn on Settings > ZScreen > Local Network and try again."),
        .sampleValues: ("ตัวอย่าง (ค่าจำลอง)", "Preview (sample values)"),
        .hintScanFirst: ("เริ่มจากเปิดเมนูฉายจอบนรถ แล้วกดสแกน QR ด้านล่าง", "Open screen projection on the bike, then scan its QR below."),
        .hintJoinWifi: ("iPhone ยังไม่ได้ต่อ Wi-Fi ของรถ กด ทำ > คัดลอกรหัส แล้วไปต่อใน ตั้งค่า > Wi-Fi",
                        "The iPhone isn't on the bike's Wi-Fi yet. Tap Do > Copy password, then join it in Settings > Wi-Fi."),
        .hintProbingLong: ("ยังไม่เจอจอ เช็กว่า iPhone ต่อ Wi-Fi รถอยู่ และจอรถเปิดหน้า QR หรือฉายจอค้างไว้",
                           "No bike yet. Check the iPhone is on the bike's Wi-Fi and the dash is showing its QR / projection screen."),
        .hintWaitingLong: ("จอรถตอบแล้วแต่ไม่เชื่อมกลับ ลองออกแล้วเข้าเมนูฉายจอบนรถใหม่ หรือเช็กสิทธิ์เครือข่ายเฉพาะที่",
                           "The bike answered but didn't connect back. Leave and reopen projection on the bike, or check Local Network access."),
        .hintStreaming: ("ล็อกจอ iPhone ได้เลย หน้าปัดจะส่งต่อเอง", "You can lock the iPhone now. The dashboard keeps going."),
        .hintDemo: ("นี่คือจอจำลองในเครื่อง ลองไปปรับหน้าตาใน ตั้งค่า > หน้าปัดบนจอรถ แล้วกลับมาดูได้",
                    "This is a pretend bike inside the phone. Change the look in Settings > Bike dashboard and come back."),
        .mirrorStep1: ("ต่อ Wi-Fi รถ และเปิดเมนูฉายจอบนรถไว้", "Join the bike's Wi-Fi and open projection on the bike."),
        .mirrorStep2: ("แตะปุ่มวงกลมด้านล่าง เลือก ZScreen แล้วกด Start Broadcast", "Tap the round button below, pick ZScreen, then Start Broadcast."),
        .mirrorStep3: ("เปิด Google Maps หรือ Waze แล้วหมุน iPhone เป็นแนวนอน", "Open Google Maps or Waze and turn the iPhone sideways."),
        .helpTitle: ("คู่มือและแก้ปัญหา", "Guide & troubleshooting"),
        .helpLink: ("ติดปัญหา? ดูวิธีแก้", "Stuck? See the fixes"),
        .helpSubtitle: ("ปัญหาที่เจอบ่อยและวิธีแก้แบบสั้นๆ", "Common problems and quick fixes"),
        .appFontNote: ("ฟอนต์ที่เลือกใช้ทั้งในแอปและบนจอรถ", "The font is used in the app and on the bike"),
        .q1: ("หาจอรถไม่เจอ", "The app can't find the bike"),
        .a1: ("1) จอรถต้องเปิดเมนูฉายจอ (หน้าที่มี QR) ค้างไว้ 2) iPhone ต้องต่อ Wi-Fi ของรถ ไม่ใช่เน็ตบ้าน 3) เปิด ตั้งค่า > ZScreen > เครือข่ายเฉพาะที่ 4) ถ้ายังไม่ได้ ใส่ IP จอรถเองใน ตั้งค่า > การเชื่อมต่อ (มักเป็น 192.168.x.1)",
              "1) Keep the bike's projection screen (the one with the QR) open. 2) The iPhone must be on the bike's Wi-Fi, not your home Wi-Fi. 3) Turn on Settings > ZScreen > Local Network. 4) Still nothing: enter the bike's IP in Settings > Connection (usually 192.168.x.1)."),
        .q2: ("สแกน QR ไม่ติด", "The QR won't scan"),
        .a2: ("จอรถสว่างจนกล้องเห็นเป็นสีขาว เลื่อน แสงกล้อง ลง ถอยออกแล้วซูมเข้า แตะที่ QR เพื่อโฟกัส หรือถ่ายรูปจอแล้วใช้ปุ่ม จากรูป",
              "The dash is bright enough to wash out the camera. Lower Camera brightness, step back and zoom in, tap the QR to focus, or take a photo and use From photo."),
        .q3: ("ภาพกระตุกหรือแตก", "The picture stutters or breaks up"),
        .a3: ("ภาพแตก ให้ลด kbps / ภาพกระตุก ให้เพิ่ม fps / ภาพเพี้ยนค้างหลังสัญญาณสะดุด ให้ตั้ง keyframe เป็น 1 อยู่ใน ตั้งค่า > ภาพและความลื่น",
              "Blocky: lower kbps. Stuttering: raise fps. Stays broken after a dropout: set keyframe to 1. All in Settings > Video."),
        .q4: ("ล็อกจอแล้วภาพหยุด", "The picture stops when I lock the phone"),
        .a4: ("อนุญาตตำแหน่งให้แอป (ใช้ให้แอปทำงานเบื้องหลัง) อย่าปัดปิดแอปจากตัวสลับแอป และปิดโหมดประหยัดพลังงานระหว่างขี่ ถ้าใช้ Mirror อยู่ จอรถจะสลับเป็นหน้าปัดเอง",
              "Allow location (it keeps the app running), don't swipe the app away, and turn off Low Power Mode while riding. During Mirror the bike switches to the dashboard on its own."),
        .q5: ("Mirror ภาพเล็กหรือกลับหัว", "Mirror is tiny or upside down"),
        .a5: ("หมุน iPhone เป็นแนวนอน เลือก เต็มจอ ในแท็บ Mirror ถ้ากลับหัวให้เปิด สลับทิศ แล้วเริ่ม Broadcast ใหม่",
              "Turn the iPhone to landscape and pick Fill in the Mirror tab. Upside down: turn on Flip, then restart the broadcast."),
        .q6: ("แอปเปิดไม่ขึ้นหลังผ่านไป 7 วัน", "The app won't open after 7 days"),
        .a6: ("เป็นข้อจำกัดของ Apple ID ฟรี เสียบสายแล้วลงทับด้วย Sideloadly ใหม่ ข้อมูลในแอปยังอยู่",
              "That's the free Apple ID limit. Plug in and install again with Sideloadly; your settings stay."),
        .q7: ("แบตหมดเร็ว", "Battery drains fast"),
        .a7: ("ล็อกจอหรือกด หรี่จอ ระหว่างขี่ ลด fps ของหน้าปัดเหลือ 5–10 และเสียบชาร์จจาก USB ของรถถ้ามี จอ iPhone กับ GPS คือส่วนที่กินแบตมากที่สุด",
              "Lock or dim the phone while riding, drop dashboard fps to 5–10, and charge from the bike's USB if it has one. The iPhone screen and GPS use the most power."),
        .q8: ("ข้อมูลปลอดภัยไหม", "Is my data safe?"),
        .a8: ("แอปไม่ต่ออินเทอร์เน็ต ไม่มีบัญชีหรือการเก็บสถิติ รับการเชื่อมต่อจากจอรถตัวที่ตอบแอปเท่านั้น ข้อมูลทั้งหมดอยู่ในเครื่อง ลบแอปแล้วหายหมด",
              "The app never uses the Internet: no accounts, no analytics. It only accepts the bike that answered it. Everything stays on the phone and is gone when you delete the app."),
        .wifiDirectWarn: ("จอนี้ใช้ Wi-Fi Direct อย่างเดียว iPhone อาจต่อไม่ได้", "This dash only offers Wi-Fi Direct, which the iPhone may not join"),
    ]
}
