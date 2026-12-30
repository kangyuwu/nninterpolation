---
name: nninterpolation
description: Make AI-generated videos (Muse, Grok Imagine, Kling, Runway, Sora, etc.) feel buttery smooth with frame interpolation. Use when writing a video generation prompt meant to be interpolated to 48fps (RIFE, concat first), when a generated or interpolated clip looks choppy or stutters, or when the user asks why some videos feel like 144fps.
---

# 補幀（Frame Interpolation）：讓 AI 影片絲滑的原理

## 第一性原理

補幀是比對前後兩張畫面，找出「每個點移到哪裡」，再算出中間的畫面。
所以順不順，不是看幀數多高，而是看畫面「好不好追蹤」、每一格的變化平不平均。
一支 60fps 但每格變化很平均的影片，看起來會比不平均的 144fps 更滑。

## 生成時的五個要素

### 1. 動作節奏要平均
- AI 影片在「畫面動得少」時，人物動作常出現「小、小、大」的跳動（每 3 格跳一次）。補幀補不掉這個節奏。
- 解法：讓鏡頭有足夠且穩定的推進，讓整個畫面一起流動，蓋過人物本身的跳動。

### 2. 形狀不能變
- 建築彎曲、物體憑空長出，補幀找不到對應點，只能糊成一團。
- 關鍵字：`rigid architecture`、`no morphing`、`camera locked level, no rotation`

### 3. 少遮擋
- 雙腿交錯、髮絲穿插、人從物體前面經過，這些忽隱忽現的地方最容易出現殘影。
- 從背後拍、慢慢走、裙擺和頭髮輕飄比較安全。

### 4. 少閃爍
- 霓虹閃爍、雨滴、忽明忽暗的光點是「出現和消失」，不是移動，補幀算不出來。
- 光點要「漂」不要「閃」：`glowing particles drifting gently, no flicker`

### 5. 單一方向、等速
- 一支影片只做一種運動，例如一路往前推。不要推到一半轉彎、停下或加速。
- 關鍵字：`steady forward dolly at constant speed, one continuous direction, no cuts, no shake`

## 提示詞範本

```
steady forward dolly at constant speed, whole scene flows smoothly, rigid architecture, no morphing, subject seen from behind walking slowly, glowing particles drifting gently, no flicker, one continuous direction, no cuts, no shake
```

## 後製流程（2026-12-30 實測後定案）

### 定案標準
- **成品一律 48fps，用 RIFE 補幀，多段先接再補。**
- **為什麼是 48 不是 60**：48 是 24 的整數倍（剛好 2 倍），每格間隔一樣。60 是 2.5 倍，實測兩種方法在 60fps 都會出現「每 5 格一輪」的高低起伏，看起來一頓一頓（下面有數字）。
- **平台上限**：Meta 官方文件寫明 IG Reels 和 Threads 影片都只收 23–60 FPS，48 在範圍內，120 不能用。
  - IG Reels：https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media#reels-specs
  - Threads：https://developers.facebook.com/docs/threads/overview （Video Specifications）
- **為什麼用 RIFE**：畫質和平均程度都比 ffmpeg 內建的 minterpolate 好。
- **為什麼先接再補**：nnreels 的段落是用上一段最後一格接下去的，接縫不是硬切。先接成一支再補，接縫的變化會被攤到 2～3 格；每段各補再接，整個跳動會擠在同一格，看起來會頓一下（RIFE 還會多一格重複畫面）。

### 實測數字（恩恩 30 秒兩幕版，爆衣段 4 秒，1088×1920）
抽格還原測試：把 24fps 拿掉一半變 12fps，讓各方法補回 24fps，再跟真的格子比。分數越高越像。

| 方法 | SSIM／PSNR／VMAF | 每 10 秒段要多久（雲端電腦：8 核 CPU、沒有顯卡） |
|---|---|---|
| FILM（Google） | 0.914／28.8／66.2 | 2 小時以上（每格 29.6 秒），不實用 |
| RIFE | 0.903／28.2／59.5 | 48fps 約 14.5 分鐘（60fps 約 30 分鐘） |
| minterpolate | 0.875／26.6／54.7 | 48fps 約 6 分鐘（60fps 約 6～8 分鐘） |
| 兩格混合（blend） | 0.671／22.1／21.4 | 很快，但會有重影 |
| 重複格（dup） | 0.621／20.0／15.6 | 很快，等於沒補 |

頓挫（每格變化量的跳動程度，越小越平均；原始 24fps 是 0.017）：

| 方法 | 48fps | 60fps |
|---|---|---|
| RIFE | 0.046 | 0.165（每 5 格一輪） |
| minterpolate | 0.092 | 0.299（每 5 格一輪，明顯：1.19、0.67、1.19 這樣的高低） |

- minterpolate 加 `scd`（切點偵測）在這批影片上沒有差別，因為接縫不是硬切。
- 3 段同時跑 minterpolate，總時間跟只跑 1 段差不多（81 秒 vs 76 秒），但只有「真的硬切換場、每段各補」時才適合同時跑。

### 在哪台電腦跑
- **岡育的 Mac（Apple A18 Pro）**：已經在 `~/nn-interp/rife-ncnn-vulkan-20221029-macos/` 裝好官方 macOS 版 RIFE（透過 MoltenVK 用 Metal 跑 GPU），**但速度還沒實際量過**。Mac 上沒有 ffmpeg，所以抽格和最後輸出要在雲端電腦做，畫面檔要來回傳。
- **雲端電腦**：RIFE 48fps 一支 30 秒影片約 45 分鐘，確定能跑。
- **規則**：第一次在 Mac 上量完 10 秒段的時間後，明顯比 14.5 分鐘快就固定用 Mac，否則留在雲端電腦。Mac 沒開機時，用雲端電腦跑 RIFE；趕時間就用 minterpolate 48fps 備案（一支約 18 分鐘）。

### 標準流程

1. **準備原始檔**：用每段 AI 生成、還沒壓縮過的 24fps 原檔，不要用已經補過或壓成輕量版的成品。
2. **無損接成一支**（先接再補）：
   ```
   ffmpeg -i m1.mp4 -i m2.mp4 -i m3.mp4 -filter_complex "[0:v][0:a][1:v][1:a][2:v][2:a]concat=n=3:v=1:a=1[v][a]" -map "[v]" -map "[a]" -c:v ffv1 -c:a flac all24.mkv
   ```
3. **拆成畫面**（雲端電腦，用無損 webp，比 png 小一半）：
   ```
   mkdir -p in out && ffmpeg -i all24.mkv -c:v libwebp -lossless 1 -compression_level 2 in/%08d.webp
   ```
4. **RIFE 補成 2 倍（24 → 48）**，不寫 `-n` 就是 2 倍：
   - Mac（把 in 資料夾打包傳到 `~/nn-interp/` 再解開）：
     ```
     cd ~/nn-interp && time ./rife-ncnn-vulkan-20221029-macos/rife-ncnn-vulkan -i in -o out -m ./rife-ncnn-vulkan-20221029-macos/rife-v4.6 -f webp
     ```
     做完把 out 資料夾打包傳回雲端電腦。檔案一次最多傳 100 MB，要先用 `split -b 95m` 切開。
   - 雲端電腦（沒有顯卡，用軟體 Vulkan）：
     ```
     rife-ncnn-vulkan -i in -o out -m rife-v4.6 -f webp -g 0 -j 2:4:2
     ```
5. **合成 48fps 輕量版**（雲端電腦）：
   ```
   ffmpeg -framerate 48 -i out/%08d.webp -i all24.mkv -map 0:v -map 1:a -c:v libx264 -preset slow -crf 24 -maxrate 4M -bufsize 8M -profile:v high -level 4.1 -pix_fmt yuv420p -g 120 -c:a aac -b:a 128k -movflags +faststart out48.mp4
   ```
6. **備案：minterpolate 48fps**（Mac 沒開、又趕時間）：
   ```
   ffmpeg -i all24.mkv -vf "minterpolate=fps=48:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:vsbmc=1" -c:v libx264 -preset slow -crf 24 -maxrate 4M -bufsize 8M -profile:v high -level 4.1 -pix_fmt yuv420p -g 120 -c:a aac -b:a 128k -movflags +faststart out48.mp4
   ```
7. 原始影片本身就有「每 3 格跳一次」的頓挫時，補幀前先加 `tmix=frames=3` 攤平（見下方診斷）。
8. **真的硬切換場時**（兩段畫面完全不同、不是用最後一格接的）：改成每段各自補再接起來，不要讓補幀在兩個不同畫面之間算中間格。這時各段可以同時跑。
9. **檢查**：看接縫前後各幾格有沒有糊掉或重影，再量每格變化量（下方指令）。
10. **上傳後再確認**：IG 或 Threads 會重新壓縮，上傳後下載回來用 `ffprobe` 看實際幀率，再用手機滑一次。（這步還沒實測過。）

### 一支 30 秒影片大概要多久
- Mac 跑 RIFE 48fps：還沒量（另外加上傳檔時間）。
- 雲端電腦跑 RIFE 48fps：約 45 分鐘。
- 雲端電腦跑 minterpolate 48fps（備案）：約 18 分鐘。

## 怎麼診斷「哪裡在頓」

把畫面分成上半（天空、背景）和下半（人物、地面），分別量每一格的變化量：

```
ffmpeg -i in.mp4 -vf "crop=iw*0.5:ih*0.4:iw*0.25:ih*0.55,signalstats,metadata=print:key=lavfi.signalstats.YDIF:file=-" -an -f null - | grep YDIF
```

- 數字很平均（例如 10.1、10.3、10.2）：很順。
- 出現規律跳動（例如 2、2、4、2、2、4）：那一區的動作本身是一頓一頓生成的，要重生成或先用 `tmix` 攤平。

## 實例

- 海邊夕陽（女孩往夕陽走、鏡頭等速跟拍）：整個畫面一起動，每格變化很平均，補幀後非常順。
- 夜晚街道（鏡頭推進慢、畫面動得少）：人物和地面出現「每 3 格跳一次」，重生成三次都一樣，最後用 `tmix=frames=3` 攤平後才變順。
