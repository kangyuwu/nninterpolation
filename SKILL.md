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

### 在哪台電腦跑（2026-12-30 實測）
- **預設：岡育的 Mac（Apple A18 Pro）**。RIFE 透過 MoltenVK 用 Metal 跑 GPU，ffmpeg 也放在同一個資料夾，整個流程都在 Mac 上做，只需要來回傳 mp4。
  - 位置：`~/nn-interp/`，裡面有 `ffmpeg`（Martin Riedl 的 arm64 靜態版 9.1，沒有裝到系統）、`rife-ncnn-vulkan-20221029-macos/`（官方 macOS 版）、`mac_interp48.sh`。
  - 10 秒段實測（241 → 482 格）：上傳 31 MB 的 mp4 26 秒、拆畫面 31 秒、RIFE 134 秒、合成 24 秒、傳回 5.5 MB 13 秒，**總共約 230 秒**。雲端電腦光補幀就要約 870 秒，Mac 快將近 4 倍。
  - 畫質一樣：Mac 的成品跟雲端電腦的 RIFE 結果比，差距全部來自輕量壓縮（同樣壓縮下 SSIM 0.853 vs 0.859，未壓縮的畫面 SSIM 約 0.996）。
- **一律只在 Mac 上補幀**（2026-12-30 岡育定為硬規則）：Mac 沒開機或連不上時，先跟岡育說，等 Mac 能用再補；雲端電腦上的補幀程式已刪除，不在雲端電腦補，也不用 minterpolate 備案。
- 不要把畫面檔（png／webp）在兩台電腦之間傳：一段 10 秒就有 0.5～1 GB，傳一次要 7～25 分鐘，比直接在雲端電腦補還慢。

### 標準流程

1. **準備原始檔**：用每段 AI 生成、還沒壓縮過的 24fps 原檔，不要用已經補過或壓成輕量版的成品。
2. **Mac 流程（唯一做法）**
   1. 把每段原始 mp4（一段約 30 MB）傳到 Mac 的 `~/nn-interp/`。
   2. 在 Mac 上無損接成一支（先接再補）：
      ```
      cd ~/nn-interp && ./ffmpeg -i m1.mp4 -i m2.mp4 -i m3.mp4 -filter_complex "[0:v][0:a][1:v][1:a][2:v][2:a]concat=n=3:v=1:a=1[v][a]" -map "[v]" -map "[a]" -c:v ffv1 -c:a flac all24.mkv
      ```
   3. 補幀加輸出，一行搞定：
      ```
      cd ~/nn-interp && time ./mac_interp48.sh all24.mkv out48.mp4
      ```
   4. 把 `out48.mp4` 傳回來就是成品。
   - `mac_interp48.sh` 的內容（拆畫面 → RIFE 2 倍 → 48fps 輕量輸出 → 刪掉暫存畫面）：
     ```
     #!/bin/bash
     set -e
     cd ~/nn-interp
     IN="$1"; OUT="$2"; F=./ffmpeg; R=./rife-ncnn-vulkan-20221029-macos
     rm -rf frames_in frames_out && mkdir frames_in frames_out
     $F -v error -i "$IN" frames_in/%08d.png
     $R/rife-ncnn-vulkan -i frames_in -o frames_out -m $R/rife-v4.6 > rife.log 2>&1
     $F -v error -y -framerate 48 -i frames_out/%08d.png -i "$IN" -map 0:v -map 1:a? -c:v libx264 -preset slow -crf 24 -maxrate 4M -bufsize 8M -profile:v high -level 4.1 -pix_fmt yuv420p -g 96 -c:a aac -b:a 128k -movflags +faststart "$OUT"
     rm -rf frames_in frames_out
     ```
     （實際檔案還會印出每一步的秒數。）
3. （已停用）雲端電腦補幀：程式已刪除，Mac 不能用時先跟岡育說，不在雲端電腦補。
4. 原始影片本身就有「每 3 格跳一次」的頓挫時，補幀前先加 `tmix=frames=3` 攤平（見下方診斷）。
5. **真的硬切換場時**（兩段畫面完全不同、不是用最後一格接的）：改成每段各自補再接起來，不要讓補幀在兩個不同畫面之間算中間格。
6. **檢查**：用 `ffprobe` 確認是 48fps、格數約是原本的 2 倍；看接縫前後各幾格有沒有糊掉或重影，再量每格變化量（下方指令）。
7. **上傳後再確認**：IG 或 Threads 會重新壓縮，上傳後下載回來用 `ffprobe` 看實際幀率，再用手機滑一次。（這步還沒實測過。）

### 一支 30 秒影片大概要多久
- Mac 跑 RIFE 48fps（預設）：約 12 分鐘（10 秒段實測約 230 秒，含傳檔）。
- （參考）以前在雲端電腦跑 RIFE 要約 45 分鐘，所以只用 Mac。

## 長片接段：用「最後一格」把影片接長、一路往前推進

AI 一次最多只能生成十幾秒。想要 20 秒以上又不想有剪接感，就用「接力」：每一段都從上一段的最後一格開始生成，像接力棒一樣，畫面完全連續。

### 為什麼會順
- 第二段的第一格就是第一段的最後一格，人物、盔甲、光線都從同一張圖出發，不會變臉、換裝。
- 人物背對鏡頭直直往前走，腿只是前後擺，不轉身、不交叉，模型最不容易畫壞。
- 目標（例如遠方的神獸）放在正前方，每一段都寫「往目標更靠近」，整支片自然有「越走越近、越來越壯觀」的推進感。

### 步驟
1. 第一段：用起始圖生成 10 秒（`duration 10`）。提示詞寫「人物往前走、鏡頭等速跟在身後、目標在正前方」。
2. 抓第一段的最後一格：
   ```
   ffmpeg -sseof -0.1 -i clip1.mp4 -frames:v 1 -q:v 2 clip1_last.jpg
   ```
3. 第二段：用 `clip1_last.jpg` 當起始圖再生成 10 秒，提示詞加上「繼續往前、離目標更近、目標變大展開」。要更長就重複第 2、3 步。
4. 接起來：第二段的第一格和第一段最後一格幾乎一樣，先拿掉第二段的第一格，接縫才不會頓一下。
   ```
   ffmpeg -i clip2.mp4 -vf "select='gte(n,1)',setpts=N/FRAME_RATE/TB" -af "atrim=start=0.0417,asetpts=PTS-STARTPTS" clip2_trim.mp4
   printf "file 'clip1.mp4'\nfile 'clip2_trim.mp4'\n" > list.txt
   ffmpeg -f concat -safe 0 -i list.txt -c:v libx264 -crf 18 -c:a aac joined.mp4
   ```
5. 最後才補幀：把接好的整支照上面的「標準流程」補到 48fps（只在 Mac 用 `mac_interp48.sh`）。整支一起補，接縫的變化會被攤平到 2～3 格。
6. 檢查接縫：抓接縫前後半秒的畫面並排看，確認沒有跳動、閃爍、變形。

### 推進提示詞範本
第一段：
```
She strides steadily forward along the path toward the giant beast ahead, walking straight away from the camera, camera tracking smoothly behind her at the same speed, hair and cape streaming, glowing particles drifting past, rigid shapes, no morphing, no flicker, no camera shake, one continuous shot.
```
第二段：
```
She keeps striding forward, getting closer to the colossal beast ahead, the beast grows larger and spreads its wings, camera tracking behind her at a constant speed, hair and cape streaming, rigid shapes, no morphing, no flicker, no camera shake, one continuous shot.
```

### 注意
- 後面幾段模型容易自己把鏡頭往後拉，人物會越來越小。想要人物一直同樣大小，就在提示詞加 `she stays the same size in frame`；想要「人變小、神獸變超大」的史詩感，就保留這種拉遠。
- 起始圖越單純越好：一條直路、人在畫面正中間、目標在正前方。

## 讓 AI 影片看起來絲滑的剪輯手法

來源：分析一部很絲滑的 8 分多鐘 YouTube AI 短片（「百鬼重工」那部；沒有記下網址）。畫面上沒有出現工具名稱或提示詞，下面是從畫面看出來的手法，不是作者公開的做法。

前面幾節講的是**一個鏡頭裡面**怎麼順：鏡頭內部照樣動作平均、形狀不變、不要中途亂切。這一節講的是**鏡頭和鏡頭之間**怎麼剪，讓整支片看起來絲滑。

| 手法 | 怎麼做 | 為什麼會順 |
|---|---|---|
| 1. 短鏡頭 | 每 2～4 秒切一個新角度。一段生成 5 秒，只挑最穩的 2～4 秒用，頭尾開始變形的格子剪掉 | AI 影片越長越容易變形（臉、武器、衣服、背景慢慢跑掉），在崩之前就切走 |
| 2. 慢動作 | 多用慢動作。生成時就寫慢動作，或後製放慢再補幀 | 動作變慢，變形和抖動比較看不出來 |
| 3. 遮蔽背景 | 加煙霧、飛散碎片，用淺景深讓背景糊掉 | 背景前後不一致的地方觀眾看不出來，眼睛只會盯著清楚的主角 |
| 4. 補幀到高幀率 | 剪好後補到高幀率。我們用 RIFE 補到 48fps，只在岡育的 Mac 上跑 | 幀數高、每格變化平均，動作才滑 |
| 5. 切在動作中間 | 切點放在動作進行到一半時，例如揮劍揮到一半、轉身轉到一半、起跳到一半；下一個鏡頭接同一個動作的後半 | 眼睛跟著動作走，比較不會注意到換了角度 |
| 6. 畫面方向一致 | 她往哪邊動、看哪邊，前後鏡頭要一樣；她和 Boss 的左右位置也不能突然對調 | 方向突然反過來，觀眾會以為她轉身了，看起來就跳 |
| 7. 光線前後一致 | 相鄰鏡頭的光線方向、顏色、亮度要一樣，每個鏡頭都寫同一組光線 | 光線一跳，切點就很明顯 |
| 8. 插入鏡頭接住連戲跳動 | 前後兩個鏡頭的武器、衣服或位置接不太上時，中間插一個 Boss 反應、手或武器的特寫 | 觀眾看到插入鏡頭，就不會拿前後兩格直接比，小跳動比較不明顯 |

補充：
- 第 3 點的煙和碎片要「漂」，不要「閃」（見前面第 4 點少閃爍）。
- 第 4 點：鏡頭之間是硬切時，每個鏡頭在 Mac 上各自補，再把 48fps 的鏡頭接起來，不要先把硬切接成一支再補，不然補幀會在兩個不同畫面之間算出糊掉的中間格（見上面「標準流程」第 5 步）。用上一段最後一格接下去、接縫不是硬切的，照舊先接再補。
- 第 8 點：插入鏡頭也是 2～4 秒，而且要符合故事板的狀態，武器、盔甲不能因此變樣。

### 英文提示詞

一個鏡頭只寫一個角度、一個動作：
```
one short shot, a single camera angle, one clear action, stable face and costume
```
慢動作：
```
slow motion, 0.5x speed
```
遮蔽背景：
```
thick drifting fog and smoke, flying debris, shallow depth of field, background softly blurred
```
切在動作中間（下一個鏡頭的開頭）：
```
the swing is already in motion at the start of the shot, continuing the same movement from the previous shot
```
畫面方向一致：
```
consistent screen direction, she keeps moving and looking toward the same side of the frame as in the previous shot
```
光線前後一致：
```
same lighting as the previous shot, same light direction, same color temperature and brightness
```
插入鏡頭：
```
cutaway to the boss reacting, close-up of its eyes and raised claw
close-up of her hand gripping the sword hilt
```

後製放慢：24fps 原檔放成一半速度，時間變 2 倍，再補幀。
```
ffmpeg -i shot.mp4 -vf "setpts=2.0*PTS" -an shot_slow.mp4
```

### 剪的順序
1. 先照故事板把每個 2～4 秒的鏡頭列出來。
2. 每個鏡頭生成約 5 秒，只留最穩的 2～4 秒。
3. 要慢動作的鏡頭，生成時寫慢動作，或後製放慢。
4. 切點放在動作中間，再檢查方向和光線。
5. 接不上的地方插入 Boss 反應或特寫。
6. 硬切的鏡頭各自在 Mac 上補到 48fps，再接起來。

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
- 恩恩討伐神蛾（Muse 背影圖起手，兩段各 10 秒用最後一格接力，當時補到 60fps）：接縫看不出來，走路很順，後半段神獸張翼、鏡頭拉遠，推進感最強。
