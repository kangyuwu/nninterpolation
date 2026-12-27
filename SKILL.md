---
name: nninterpolation
description: Make AI-generated videos (Muse, Grok Imagine, Kling, Runway, Sora, etc.) feel buttery smooth with frame interpolation. Use when writing a video generation prompt meant to be interpolated to 60fps, when a generated or interpolated clip looks choppy or stutters, or when the user asks why some videos feel like 144fps.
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

## 後製流程

1. AI 生成的原始影片多半是 24fps。
2. 新手：丟進 CapCut，開「智慧補幀」，用 60fps 匯出。
3. 進階（ffmpeg）：
   - 一般情況直接補到 60fps：
     ```
     ffmpeg -i in.mp4 -vf "minterpolate=fps=60:mi_mode=mci:mc_mode=aobmc:vsbmc=1" -c:v libx264 -crf 20 out.mp4
     ```
   - 如果原始影片有「每 3 格跳一次」的頓挫，先把每 3 格平均（像動態模糊）把跳動攤平，再補幀：
     ```
     ffmpeg -i in.mp4 -vf "tmix=frames=3,minterpolate=fps=60:mi_mode=mci:mc_mode=aobmc:vsbmc=1" -c:v libx264 -crf 20 out.mp4
     ```
4. 多段接在一起時，前後段的前進方向要一致，換場才不會有頓點。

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
