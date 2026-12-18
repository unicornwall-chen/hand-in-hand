# 牽牽手大冒險 2.5D

芯芯與星星的 20 關雙人合作解謎網頁遊戲（Godot 4.3）。

▶ 開始玩：https://unicornwall-chen.github.io/hand-in-hand/

- 單人：一人輪流操作兩個角色
- 雙手機：一人建立房間，另一人輸入 4 碼房號或掃 QR Code 加入

## 專案結構
- `project.godot`、`scenes/`、`scripts/`、`assets/`：Godot 原始專案
- `web_extra/`：網頁版額外載入的 JS（PeerJS 連線、jsQR 掃碼、hand_in_hand_net.js 連線橋接）
- `.github/workflows/deploy-web.yml`：推送到 main 後自動用 Godot 4.3 匯出網頁版並發佈到 GitHub Pages

## 2026-12-18 修正（P1–P18）
連線角色錯誤、角色衝突、斷線提示與重連、心跳逾時、暫停／重玩／回選關同步、房主主控機關狀態、存檔槽互換、QR 長度、長螢幕點擊範圍、機關重疊、木柵踏板位置、過關音效、重複過關、雙重點擊、夥伴走路動畫、存檔備份與嵌入框提示。

P19：介面層與天空底色攔截點擊，導致手機點地移動、虛擬搖桿都無效（原版就有）。發佈前會自動跑 `tests/test_move.tscn` 移動測試。

P20：走路時腳會前後擺動（角色圖拆成 char_xxx_body／_leg_back／_leg_front 三層）。

P21：iPhone 靜音模式下也會播放遊戲聲音（navigator.audioSession = playback）；發佈前檢查音效載入與音樂播放。
