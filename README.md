# nninterpolation

補幀（Frame Interpolation）：讓 AI 生成影片變絲滑的原理、提示詞要素和後製流程。

生成時注意五件事：

1. 動作節奏要平均
2. 形狀不能變
3. 少遮擋
4. 少閃爍
5. 單一方向、等速

另外有一節「讓 AI 影片看起來絲滑的剪輯手法」：短鏡頭、慢動作、遮蔽背景、補幀到高幀率、切在動作中間、畫面方向與光線一致、插入鏡頭。

完整規則請見 [SKILL.md](SKILL.md)。

## 使用方式

將此儲存庫放入支援 Skills 的環境所使用的技能目錄，保留資料夾名稱 `nninterpolation` 和其中的 `SKILL.md`。可使用 `$nninterpolation` 明確呼叫，實際自動載入依環境而定。
