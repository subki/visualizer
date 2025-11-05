# ==============================================
# Setup Script - propan_color_changer (Full)
# ==============================================

$project = "propan_color_changer"
$package = "com.propan.visualizer"
$opencvUrl = "https://github.com/opencv/opencv/releases/download/4.8.0/opencv-4.8.0-android-sdk.zip"
$opencvZip = "opencv-4.8.0-android-sdk.zip"
$opencvDir = "OpenCV-android-sdk"

Write-Host "🚀 Membuat project Flutter $project ..."
flutter create $project --org $package --platforms android

Set-Location $project

# Update minSdkVersion dan konfigurasi Gradle
Write-Host "🔧 Mengatur Gradle dan SDK ..."
(Get-Content android/app/build.gradle) -replace 'minSdkVersion [0-9]+', 'minSdkVersion 24' | Set-Content android/app/build.gradle

# Download OpenCV SDK
Write-Host "⬇️ Mengunduh OpenCV 4.8.0 SDK ..."
Invoke-WebRequest $opencvUrl -OutFile $opencvZip
Expand-Archive $opencvZip -DestinationPath .

# Pindahkan OpenCV SDK ke folder android
Write-Host "📦 Menyiapkan OpenCV SDK ..."
Move-Item -Path "$opencvDir/sdk" -Destination "android/app/opencv" -Force

# Tambahkan konfigurasi CMakeLists.txt
@"
cmake_minimum_required(VERSION 3.4.1)
set(OpenCV_DIR src/main/opencv/native/jni)
find_package(OpenCV REQUIRED)
target_link_libraries(${CMAKE_PROJECT_NAME} \${OpenCV_LIBS})
"@ | Set-Content android/app/CMakeLists.txt

# Tambahkan dependencies di pubspec.yaml
Write-Host "📦 Menambahkan dependencies Flutter ..."
@"
dependencies:
  flutter:
    sdk: flutter
  image_picker: ^1.0.7
  http: ^1.2.2
  path_provider: ^2.1.2
  flutter_image_compress: ^2.2.0
"@ | Out-File -Append pubspec.yaml -Encoding UTF8

# Tambahkan kode Kotlin (MainActivity)
$mainKotlin = "android/app/src/main/kotlin/com/propan/visualizer/MainActivity.kt"
New-Item -ItemType File -Force -Path $mainKotlin | Out-Null

@"
package com.propan.visualizer

import android.graphics.BitmapFactory
import android.graphics.Bitmap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.opencv.android.OpenCVLoader
import org.opencv.core.*
import org.opencv.imgproc.Imgproc
import org.opencv.android.Utils

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.propan.visualizer/color"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        OpenCVLoader.initDebug()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler {
            call, result ->
            when (call.method) {
                "floodFill" -> {
                    val path = call.argument<String>("path")!!
                    val x = call.argument<Int>("x")!!
                    val y = call.argument<Int>("y")!!
                    val color = call.argument<List<Int>>("color")!!
                    val bmp = BitmapFactory.decodeFile(path)

                    val mat = Mat()
                    Utils.bitmapToMat(bmp, mat)
                    val seed = Point(x.toDouble(), y.toDouble())
                    val fillColor = Scalar(color[0].toDouble(), color[1].toDouble(), color[2].toDouble())
                    Imgproc.floodFill(mat, Mat(), seed, fillColor)

                    val resultBmp = Bitmap.createBitmap(mat.cols(), mat.rows(), Bitmap.Config.ARGB_8888)
                    Utils.matToBitmap(mat, resultBmp)

                    val outputPath = path.replace(".jpg", "_colored.jpg")
                    val out = java.io.FileOutputStream(outputPath)
                    resultBmp.compress(Bitmap.CompressFormat.JPEG, 95, out)
                    out.close()

                    result.success(outputPath)
                }
                else -> result.notImplemented()
            }
        }
    }
}
"@ | Set-Content $mainKotlin

# Tambahkan main.dart Flutter
@"
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'color_changer_native.dart';
import 'color_changer_api.dart';

void main() => runApp(PropanApp());

class PropanApp extends StatefulWidget {
  @override
  State<PropanApp> createState() => _PropanAppState();
}

class _PropanAppState extends State<PropanApp> {
  File? _image;
  String _mode = 'native';
  final picker = ImagePicker();

  Future<void> pickImage() async {
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) setState(() => _image = File(picked.path));
  }

  Future<void> changeColor() async {
    if (_image == null) return;
    if (_mode == 'native') {
      await ColorChangerNative.floodFill(_image!.path, 568, 388, [255, 0, 0]);
    } else {
      await ColorChangerApi.colorize(_image!.path, 568, 388, [255, 0, 0]);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: Text('Propan Color Changer')),
        body: Column(
          children: [
            if (_image != null)
              Expanded(child: Image.file(_image!))
            else
              Expanded(child: Center(child: Text('No image selected'))),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DropdownButton<String>(
                  value: _mode,
                  items: const [
                    DropdownMenuItem(value: 'native', child: Text('Native')),
                    DropdownMenuItem(value: 'api', child: Text('API')),
                  ],
                  onChanged: (v) => setState(() => _mode = v!),
                ),
                const SizedBox(width: 16),
                ElevatedButton(onPressed: pickImage, child: Text('Pick Image')),
                const SizedBox(width: 16),
                ElevatedButton(onPressed: changeColor, child: Text('Change Color')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
"@ | Set-Content lib/main.dart

# Tambahkan color_changer_native.dart
@"
import 'package:flutter/services.dart';

class ColorChangerNative {
  static const _channel = MethodChannel('com.propan.visualizer/color');

  static Future<String> floodFill(String path, int x, int y, List<int> rgb) async {
    final result = await _channel.invokeMethod('floodFill', {
      'path': path,
      'x': x,
      'y': y,
      'color': rgb,
    });
    return result;
  }
}
"@ | Set-Content lib/color_changer_native.dart

# Tambahkan color_changer_api.dart
@"
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ColorChangerApi {
  static Future<void> colorize(String path, int x, int y, List<int> color) async {
    final req = http.MultipartRequest('POST', Uri.parse('http://example.com/api/colorize'));
    req.fields['x'] = x.toString();
    req.fields['y'] = y.toString();
    req.fields['color'] = jsonEncode(color);
    req.files.add(await http.MultipartFile.fromPath('image', path));
    await req.send();
  }
}
"@ | Set-Content lib/color_changer_api.dart

# Zip project
Set-Location ..
Compress-Archive -Path $project -DestinationPath "$project_full.zip"

Write-Host "✅ Project complete! File: $project_full.zip"
