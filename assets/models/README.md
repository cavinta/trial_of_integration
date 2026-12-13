# On-Device Face Verification Model

Place `mobilefacenet.tflite` in this directory (`assets/models/mobilefacenet.tflite`).

Expected specification:
- Input tensor: `[1, 112, 112, 3]` (`float32`, RGB normalized with `(channel - 127.5) / 128.0`)
- Output tensor: `[1, 192]` (`float32` face embedding)

Download command (Windows PowerShell from project root):
```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/MCarlomagno/FaceRecognitionAuth/master/assets/mobilefacenet.tflite" -OutFile "assets/models/mobilefacenet.tflite"
```
