# MINEBLAST: SWEEPER PROTOCOL (Blender 4.0 + Godot 4.3)

![3D Asset Showcase](docs/showcase.png)

將**炸彈超人 × 踩地雷 × Roguelike 構築 × 四大 NPC 機制**融合成一款完整的 3D 動作推理闖關遊戲。

## 專案結構
- `blender/generate_assets.py` — Blender 4.0 Python 腳本，程序化建立並匯出 17 個 PBR 風格化 `.glb` 3D 模型至 `godot/assets/models/`
- `blender/render_showcase.py` — Blender Cycles 3D 模型展示圖算圖腳本
- `godot/project.godot` — Godot 4.3 專案設定檔
- `godot/scenes/Main.tscn` — 主 3D 競技場場景（含天光、陰影、ACES 色調、發光後製、攝影機）
- `godot/scripts/GameManager.gd` — 完整四層融合玩法、Roguelike 強化三選一、動作手感（衝刺／踢彈／聲納／頓幀／震屏）
- `godot/scripts/HUD.gd` — 頂部狀態列、樓層／Boss 快捷切換、Roguelike 三選一視窗、即時日誌
- `godot/scripts/SFX.gd` — 內建 `AudioStreamGenerator` 程序化復古街機音效合成器

## 如何執行與遊玩
1. **開啟遊戲**：使用 **Godot 4.3+** 匯入並開啟 `godot/project.godot`，按下 `F5` 直接遊玩。
2. **重新產生 3D 模型**（可選，已預先產好 17 個 `.glb`）：
   ```bash
   blender --background --python blender/generate_assets.py
   ```

## 操作方式
- `WASD` / `方向鍵`：3D 移動（具轉角輔助與奔跑彈跳動畫）
- `Space`：放置 3D 炸彈
- `Shift`：戰術衝刺（具無敵幀，可在踩雷 0.65 秒警告內脫險）
- `E`：踢飛前方炸彈
- `F` 或 `滑鼠左／右鍵點擊地板`：透過 3D 射線精準插旗／拔旗
- `Q`：聲納掃描（安全揭露周圍 3×3 地板數字，不引爆地雷）
- `R`：重新開始本層

## 四層融合關卡流程（含層間 Roguelike 三選一強化）
1. **Floor 1 — 雷區牧羊場**：狂暴衝撞獸、排雷工兵怪、重裝鐵盾兵；靠炸彈震退與插假旗把敵人趕進雷區殉爆秒殺。
2. **Floor 2 — 擬態獵殺窟**：潛伏地底的膽小地雷鼠與母體雷后會隨爆炸移動，地板 3D 數字即時閃爍變動；插旗鎖定後轟殺，同時清除遮蔽數字的干擾史萊姆。
3. **Floor 3 — 雷區大淘金**：雙色 3D 數字（紅＝地雷、藍＝寶石），與哥布林礦工、炸彈大盜、地城守衛混戰，收滿 500G 並在 90 秒內抵達右下角發光傳送門撤離。
4. **Floor 4 — 雷區巨獸討伐**：可自由挑戰 **機械鑽地蟲**、**磁力機甲**、**幻術師魔王**，利用地雷殉爆造成巨額破甲重擊。
