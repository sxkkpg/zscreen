# ZScreen

ZScreen (ชื่อเดิม MotoLink, MotoScreen) เป็นแอป iPhone สำหรับส่งหน้าปัดและหน้าจอขึ้นจอ TFT ของมอเตอร์ไซค์ที่ใช้ระบบ EasyConn / Carbit
(จอที่ขึ้น QR ให้สแกนตอนจะเชื่อมมือถือ) ทำมาเพื่อ Zontes 125X และ 150X เป็นหลัก

ไม่ใช่แอปทางการ ไม่ได้อยู่บน App Store ต้องลงเองด้วย Sideloadly

[English summary](#english)

---

## ทำอะไรได้

- **หน้าปัด** ความเร็วจาก GPS นาฬิกา ทิศ ระยะทริป ความเร็วสูงสุด และแบต iPhone ขึ้นจอรถ
  ล็อกจอ iPhone ระหว่างขี่ได้ ภาพยังส่งต่อ
- **Mirror** ส่งทั้งหน้าจอ iPhone ขึ้นจอรถ ใช้กับ Google Maps, Apple Maps หรือ Waze ได้
  iOS จะหยุดการแชร์จอเองเมื่อล็อกเครื่อง พอเป็นแบบนั้นแอปจะสลับจอรถไปเป็นหน้าปัดให้
- **ปรับหน้าตาได้** ชุดสีสำเร็จรูป หรือเลือกสีเองทีละส่วน มี 3 รูปแบบหน้าปัด 4 แบบฟอนต์
  เลือก km/h หรือ mph นาฬิกา 12/24 ชม. เลือกข้อมูลที่จะแสดง ตั้งเตือนความเร็วเกิน ใส่รูปพื้นหลังได้
- ธีมแอป มืด / สว่าง / ตามระบบ ภาษาไทยและอังกฤษ เปลี่ยนในแอปได้ทันที
- **โหมดสาธิต** มีจอรถจำลองอยู่ในแอป ลองได้โดยไม่ต้องมีรถ

## ใช้กับอะไรได้บ้าง

- iPhone ที่เป็น iOS 16 ขึ้นไป
- รถที่จอมี QR สำหรับเชื่อมมือถือ (MotoPlay / EasyConnect) ทดสอบโปรโตคอลกับ Zontes 125X/150X
  รุ่นอื่นที่ใช้จอ Carbit แบบเดียวกันมีโอกาสใช้ได้ แต่ยังไม่ได้ลอง
- คอม Windows หรือ Mac สำหรับลงแอปครั้งแรก

---

## ติดตั้ง

### 1. โหลดไฟล์แอป
ไปที่หน้า [Releases](../../releases/latest) แล้วโหลด `ZScreen.ipa`

ถ้าอยาก build เอง ให้ fork repo นี้ แล้วรอ GitHub Actions สร้างไฟล์ให้ในหน้า Releases ของ fork

### 2. ลงโปรแกรมบนคอม (Windows)
1. iTunes และ iCloud **เวอร์ชันจากเว็บ Apple** (ห้ามเป็นตัวจาก Microsoft Store)
2. [Sideloadly](https://sideloadly.io) โหลดจากเว็บนี้เท่านั้น เพราะมีเว็บปลอมเยอะ

ถ้าเครื่องมี iTunes จาก Microsoft Store อยู่ ให้ถอนออกก่อน หรือใช้คำสั่งนี้ใน PowerShell (Run as administrator):
```
Get-AppxPackage -AllUsers *iTunes* | Remove-AppxPackage -AllUsers
```

ใน iTunes ให้ปิดการซิงค์อัตโนมัติด้วย: แก้ไข > การตั้งค่า > อุปกรณ์ > ติ๊ก "ป้องกันไม่ให้... เชื่อมข้อมูลโดยอัตโนมัติ"

### 3. ลงแอปเข้า iPhone
1. เสียบสาย iPhone แล้วกด "เชื่อถือ" บนเครื่อง
2. เปิด Sideloadly แล้วลาก `ZScreen.ipa` ไปวางที่ไอคอน IPA
3. ใส่ Apple ID แล้วกด Start (แนะนำให้ใช้ Apple ID สำรอง ไม่ใช่บัญชีหลัก)
4. บน iPhone
   - ตั้งค่า > ความเป็นส่วนตัวและความปลอดภัย > โหมดนักพัฒนา > เปิด แล้วรีสตาร์ต
   - ตั้งค่า > ทั่วไป > VPN และการจัดการอุปกรณ์ > กด Apple ID ที่ใช้ > เชื่อถือ

Apple ID ฟรีทำให้แอปหมดอายุทุก 7 วัน ต้องเสียบสายแล้วกด Start ใหม่ ข้อมูลในแอปยังอยู่

---

## ใช้งาน

**ครั้งแรก**
1. เปิดแอป เลือกภาษา กด "เริ่มตั้งค่า" แล้วกด "อนุญาตทั้งหมด"
   - เครือข่ายเฉพาะที่: ต้องอนุญาต ไม่งั้นหาจอไม่เจอ
   - ตำแหน่ง: ใช้วัดความเร็ว และให้แอปทำงานต่อตอนล็อกจอ
   - กล้อง: ใช้สแกน QR
2. ลองกด "โหมดสาธิต" ดูก่อนได้

**ที่รถ**
1. เปิดเมนูฉายจอบนรถจนขึ้น QR
2. ในแอปกด "สแกน QR บนจอรถ" ถ้าจอรถสว่างจนกล้องจับไม่ติด เลื่อน "แสงกล้อง" ลง หรือถอยออกแล้วซูมเข้า
   ถ่ายรูปจอแล้วกด "จากรูป" ก็ได้
3. กด "ทำ" > "คัดลอกรหัส Wi-Fi" แล้วไปต่อ Wi-Fi ของรถใน ตั้งค่า > Wi-Fi
   (ต่อเองครั้งเดียว ครั้งต่อไป iPhone จะต่อให้)
4. กลับมาที่แอป กด "เชื่อมต่อจอรถ" แล้วล็อกจอได้เลย

**Mirror**
แท็บ Mirror > แตะปุ่มวงกลม > เลือก ZScreen > Start Broadcast แล้วเปิดแอปแผนที่ หมุน iPhone
เป็นแนวนอนภาพจะเต็มจอรถพอดี

**ปรับหน้าตา**
ตั้งค่า > หน้าปัดบนจอรถ มีภาพตัวอย่างให้ดูตอนปรับ

---

## อัปเดตแอป

**ถ้าใช้ไฟล์จาก Releases** โหลด `ZScreen.ipa` ตัวใหม่ แล้วลงทับด้วย Sideloadly เหมือนเดิม

**ถ้าแก้โค้ดเอง** (ต้องมี Git)
```
.\scripts\update.ps1 "อธิบายสิ่งที่แก้"
```
สคริปต์จะ commit และ push ให้ จากนั้น GitHub Actions จะ build แล้วปล่อยไฟล์ใหม่ใน Releases
ลิงก์ไฟล์ล่าสุดใช้ได้ตลอด: `releases/latest/download/ZScreen.ipa`

---

## ข้อจำกัด

- Mirror ทำงานตอนล็อกจอไม่ได้ เพราะ iOS ไม่อนุญาต แอปเลยสลับไปส่งหน้าปัดแทน
- แอปต่อ Wi-Fi ให้เองไม่ได้ เพราะ Apple ID ฟรีไม่มีสิทธิ์นี้
- ดึงข้อมูลจากรถ (น้ำมัน รอบเครื่อง) ไม่ได้ จอส่งมาแค่ภาพกับการสัมผัส ความเร็วในแอปจึงมาจาก GPS
- หน้าปัดต้องเปิดแอปไว้ หรือล็อกจอไว้ ถ้าปิดแอปจากตัวสลับแอป การเชื่อมต่อจะหยุด

## ความปลอดภัย

แอปไม่ส่งข้อมูลออกเน็ต และรับการเชื่อมต่อเฉพาะจากจอรถที่ตอบ probe เท่านั้น รายละเอียดอยู่ใน [SECURITY.md](SECURITY.md)

---

## ทำงานยังไง

จอรถเปิด Wi-Fi ของตัวเอง มือถือเปิดพอร์ต 10920–10922 รอไว้ แล้วส่ง probe ไปที่จอที่พอร์ต 10930
จอจะเชื่อมกลับมา จับมือ (มีลายเซ็น RSA) บอกขนาดภาพที่ต้องการ แล้วดึงภาพ H.264 ไปทีละเฟรม

ตอนเปิดจอ แอปใช้ hardware encoder ของ iPhone พอล็อกจอ iOS จะไม่ให้ใช้ตัวนี้ แอปจึงสลับไปใช้ encoder
ที่เขียนขึ้นเอง ส่งเฉพาะช่องภาพที่เปลี่ยน ช่องที่ไม่เปลี่ยนส่งเป็น "ใช้ภาพเดิม" เฟรมที่ไม่มีอะไรเปลี่ยน
มีขนาดประมาณ 10 ไบต์ เลยกินแบตน้อย

```
ios/MotoLink/                  แอป (SwiftUI) ชื่อโฟลเดอร์และ bundle id ยังเป็น MotoLink เพื่อให้ลงทับเวอร์ชันเก่าได้
ios/Broadcast/                 ส่วนเสริม Mirror (ReplayKit)
ios/Packages/EasyConnKit/      โปรโตคอล, encoder, จอจำลอง + เทส
tools/                         ตัวทดสอบกับรถด้วยคอม (Python)
design/                        ไอคอนแอป (SVG + สคริปต์สร้าง)
```

**ทดสอบกับรถด้วยคอม** (ไม่ต้องใช้ iPhone) ต่อคอมเข้า Wi-Fi รถ แล้วรันใน `tools`
```
pip install cryptography
```
```
python dash_test.py
```
ต้องมี ffmpeg ด้วย เพิ่ม `--encoder pcm` เพื่อทดสอบภาพแบบตอนล็อกจอ

---

## ที่มา

โปรโตคอล EasyConn/Carbit มาจากการ reverse engineering ของโปรเจกต์เหล่านี้
- [OpenCfMoto](https://github.com/zanderp/open-cfmoto) โดย Alexandru (zanderp)
- [RideScreen AA](https://github.com/mgb1982/ridescreen-aa) โดย Manel (mgb1982) ซึ่งเพิ่มการรองรับ Zontes
- [Zoontes_Navigate](https://github.com/james0058/Zoontes_Navigate) ส่วน Swift ของโปรโตคอลที่ใช้เป็นฐาน

encoder แบบจอดับ การสลับ encoder ระบบปรับหน้าปัด และหน้าตาแอปเขียนขึ้นใหม่ในโปรเจกต์นี้

## สัญญาอนุญาต

GNU AGPL-3.0 เหมือนโปรเจกต์ต้นทาง (ดู [LICENSE](LICENSE)) ใช้ แก้ และแจกต่อได้ แต่ต้องเปิดซอร์สด้วยเงื่อนไขเดียวกัน

ไม่มีส่วนเกี่ยวข้องกับ Zontes, CFMoto หรือ Carbit ชื่อเหล่านี้เป็นเครื่องหมายการค้าของเจ้าของ
ใช้ตามความเสี่ยงของตัวเอง อย่าใช้งานแอประหว่างขับขี่

---

<a id="english"></a>
## English

ZScreen sends a dashboard (GPS speed, clock, heading, trip, battery) or the whole iPhone screen to
motorcycle TFT dashes that use EasyConn/Carbit (the ones that show a pairing QR code), built for the
Zontes 125X/150X. The dashboard keeps streaming while the phone is locked, using a small software
H.264 encoder (I_PCM + P_Skip macroblocks) when iOS takes the hardware encoder away. When a Mirror
broadcast ends on lock, the bike switches to the dashboard.

Install the `.ipa` from [Releases](../../releases/latest) with [Sideloadly](https://sideloadly.io).
iOS 16 or later. Free Apple IDs need a re-install every 7 days.

The protocol work comes from [OpenCfMoto](https://github.com/zanderp/open-cfmoto),
[RideScreen AA](https://github.com/mgb1982/ridescreen-aa) and
[Zoontes_Navigate](https://github.com/james0058/Zoontes_Navigate). AGPL-3.0. Not affiliated with
Zontes, CFMoto or Carbit.
