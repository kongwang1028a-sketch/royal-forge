# 王都鍛造師 M0：鍛造原型

用 Godot **4.7.2 stable** 製作，請勿升級版本。

## 開啟
1. 到 godotengine.org 下載 Godot 4.7.2（標準版，不需要 .NET 版）。
2. 開啟 Godot，選「匯入」，選擇這個資料夾的 `project.godot`。
3. 按 F5 執行。

## 操作
| 動作 | 按鍵 |
|---|---|
| 鼓風、加熱（按住）／落鎚、正火 | 空白鍵，或滑鼠左鍵點畫面 |
| 夾出、送回、下一步 | E |
| 磁鐵測試／切換水、油 | M／Tab |
| 研磨修正角度 | A、D 或左右方向鍵 |
| 設定 | Esc |

## 想調手感
改 `data/balance.json`（節奏、判定、爐溫、研磨難度）與 `data/weapons.json`（武器目標與售價）。
鍛造公式在 `forge/forge_math.gd`，修改後要同步更新測試。

## 檔案
- `forge/forge_math.gd`：規格第 4 節公式；`forge_session.gd`：流程規則，不碰畫面
- `forge/forge_report.gd`：失敗原因診斷；`forge_world.gd`：3D 佈景；`forge_scene.gd`：主流程與輸入
- `ui/`：介面；`core/`：音效與設定

## 測試
```
godot --headless --path . --import
godot --headless --path . -s tests/test_forge.gd
godot --path . --fixed-fps 60 res://tests/play_through.tscn -- <截圖資料夾>
```
