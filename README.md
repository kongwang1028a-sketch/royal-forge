# 王都鍛造師 1.5.1

用 Godot **4.7.2 stable** 製作，請勿升級版本。

## 開啟
1. 到 godotengine.org 下載 Godot 4.7.2（標準版，不需要 .NET 版）。
2. 開啟 Godot，選「匯入」，選擇這個資料夾的 `project.godot`。
3. 按 F5 執行。

## 操作
| 動作 | 鍵盤滑鼠 | 手把 |
|---|---|---|
| 移動／奔跑 | WASD／Shift | 左搖桿／按下左搖桿 |
| 輕攻擊／重攻擊 | 滑鼠左鍵或 J／右鍵或 K | RB／Y |
| 翻滾 | 空白鍵 | B |
| 武器技 | 按住重攻擊，刀身發亮後放開 | 按住 Y |
| 看破 | 快被打中時才翻滾 | 同左 |
| 喝藥／鎖定 | Q／Tab | X／按下右搖桿 |
| 互動、繼續對話 | E | A |
| 選單 | Esc 或 I | Start |
| 鍛造：主要動作／下一步 | 空白鍵／E | A／X |
| 鍛造：磁鐵／切換水油 | M／Tab | Y／LB |
| 鍛造：研磨 | A、D | 左搖桿 |

按鍵可以在「設定 → 更改按鍵」調整。

## 想改內容
| 想改什麼 | 檔案 |
|---|---|
| 鍛造手感、時間、疲勞、價格、玩家動作影格 | `data/balance.json` |
| 武器目標、攻擊力 | `data/weapons.json` |
| 敵人與王的血量、招式 | `data/enemies.json` |
| 常客訂單、對話、請託 | `data/customers.json` |
| 主線台詞、約會、結局 | `data/story.json`、`data/romance.json`、`data/endings.json` |
| 頭目部位、鑲嵌效果、來客、名聲、成就、試煉祝福 | `data/plus.json` |
| 金屬、木頭、石頭的貼圖 | `tools/make_pbr.py` |
| 地圖大小、敵人與礦點位置 | `data/stages.json` |

## 程式結構
- `core/game.gd`：全部遊戲狀態與規則（時間、經濟、訂單、存檔），不碰畫面
- `core/main.gd`：流程、互動、選單；`core/controls.gd`：按鍵；`core/audio.gd`：聲音
- `story/story.gd`：劇情觸發、目標文字、人物出現位置
- `world/`：地點、人物模型（`humanoid.gd`，造型工具在 `sculpt.gd`）、佈景；魔物造型在 `combat/monster_model.gd`；`combat/`：玩家、敵人、同伴
- `forge/`：鍛造；`ui/`：介面

## 測試
```
godot --headless --path . --import
godot --headless --path . -s tests/test_forge.gd                              # 鍛造公式與流程
godot --headless --path . res://tests/test_game.tscn                          # 經濟、訂單、死亡、存檔、資料
godot --headless --fixed-fps 60 --path . res://tests/test_plus.tscn          # 1.1 與 1.3 版的功能
python3 tools/check_font.py                                                   # 字型有沒有缺字（改完台詞一定要跑）
godot --headless --fixed-fps 60 --path . res://tests/coach_test.tscn          # 只照教學提示操作
SEED=3 SKILL=0.8 godot --headless --fixed-fps 60 --path . res://tests/full_run.tscn   # 自動玩家通關
```
`SKILL` 是自動玩家的閃避成功率。需要截圖時改用有螢幕的環境，並在最後加上 `-- <資料夾>`。
