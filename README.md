# Still — 胶片滤镜相机

一款对标 Dazz 质感的复古胶片相机，包含 **iOS 原生 Metal 渲染核心** 与 **Expo Go 交互原型**。

## 命名寓意
**Still**：取“静帧 / 定格瞬间”之意，克制、极简，专注于胶片色彩与光学质感。

## 目录结构
- `ios-core/`：iOS 原生核心（`AVFoundation` + `CVMetalTextureCache` 零拷贝 + 3D LUT + Halation/颗粒/暗角/漏光 Shader）
- `expo-ui/`：Expo Go (React Native + TypeScript) 极简拟物 UI 原型

## 内置相机预设
| 预设 | 风格 | 默认画幅 | 日期水印 |
| :--- | :--- | :--- | :--- |
| **CPM35** | 暖调日常 35mm 胶片 | 4:3 | 支持 |
| **Fuji NC** | 富士 Classic Neg 风格（含 `FujiNC.cube`） | 4:3 | 支持 |
| **D Classic** | 柔和怀旧方画幅 | 1:1 | 支持 |
| **CCD-R** | 清透便携数码 CCD（带边缘色散） | 4:3 | 无 |
| **135 Half** | 高颗粒半格胶片 | 3:2 | 支持 |

> 所有相机均支持独立切换 **`16:9` / `4:3` / `1:1`** 拍摄比例，并支持 **Exposure / Intensity / Grain / Vignette** 独立微调与重置。

## Expo Go 快速预览
```powershell
cd expo-ui
npm install
npx expo start
```
