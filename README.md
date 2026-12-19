# ASMRealm｜第 36 組
組合語言與系統程式期末專題。使用 NASM x86-64 與 Windows API 製作的五款文字介面遊戲，共用一套終端機輸入與繪圖函式。
## 快速開始
1. 在 64 位元 Windows 解壓縮整份繳交檔。使用現成的執行檔即可遊玩，無須安裝編譯器。
2. 開啟 build 資料夾，確認 menu.exe 和下表的五個執行檔放在一起。
3. 執行 menu.exe，用 ↑ / ↓ 選擇遊戲，按 Enter 開始。
4. 在遊戲中按 Esc 返回選單。在主選單按 Esc 結束程式。
## 遊戲操作
遊戲與檔名
目標
操作
Snake · snake.exe
吃食物並避開牆壁與身體
方向鍵或 WASD 移動，結束後按空白鍵重玩
Minesweeper · minesweeper.exe
根據數字找出安全格
滑鼠左鍵翻格、右鍵插旗，空白鍵開新局
Breakout · breakout.exe
用擋板反彈球，擊破磚塊
← / → 或 A / D 移動，空白鍵發球或在結束後重玩
2048 · 2048.exe
滑動並合併相同數字
方向鍵或 WASD 移動，R 或空白鍵開新局
PathFill · pathfill.exe
走完其他可走格後再進入終點 E
方向鍵或 WASD 移動，Z 復原，R 重設，P / N 切關，F1 查看解答
## 從原始碼編譯
從 GitHub 下載的原始碼不含執行檔。請安裝 NASM 和 MinGW-w64 的 64 位元 GCC，將兩者加入 PATH。在含有 build.ps1 的專案根目錄開啟 PowerShell，依序執行：
```powershell
nasm -v
gcc -dumpmachine
.\build.ps1
Get-ChildItem .\build\*.exe
.\build\menu.exe
```
GCC 目標應為 x86_64-w64-mingw32。若 PowerShell 的執行原則限制腳本，請使用符合電腦管理規範的環境，或直接使用繳交包內的執行檔。
建置腳本先組譯 src/term_api.asm，再將共用物件檔分別連結到主選單和各遊戲。請確認沒有組譯或連結錯誤，且產生六個 EXE。若選單顯示「Cannot launch game」，請先檢查對應檔名、位置和編譯輸出。
## 原始碼導覽
- src/menu.asm 控制選單與遊戲程序的啟動、等待及返回。
- src/term_api.asm 與 include/term_api.inc 提供共用的終端機函式及介面定義。
- src/ 其餘五個 ASM 檔分別實作各款遊戲。
- include/levels.inc 已包含 PathFill 關卡。一般建置無須執行 tools/ 內的 Python 關卡產生與篩選工具。
