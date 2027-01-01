# Blood + Svelte 5 踏地雷（Minesweeper）

一個結合 **Blood language（WebAssembly）** 作為核心遊戲引擎與 **Svelte 5（Vite）** 作為前端介面的可執行踏地雷專案。

## 專案結構

```text
minesweeper-blood-svelte/
├── blood/                 # Blood 語言核心引擎（純邏輯、免 GC、單元測試、@export Wasm）
│   ├── package.blood      # Blood 套件與 ffi.symbols 匯出設定
│   └── main.blood         # 棋盤狀態、布雷演算法、洪水展開（iterative flood-fill）、chord 與單元測試
└── web/                   # Svelte 5 + Vite 前端應用
    ├── public/
    │   └── minesweeper.wasm  # 由 Blood 編譯產出的 15 KB WebAssembly 模組
    └── src/
        ├── lib/engine.js  # JS <-> Blood Wasm 記憶體橋接層
        ├── App.svelte     # 互動棋盤 UI、難度切換、插旗模式、計時器
        ├── app.css
        └── main.js
```

## 特色

- **Blood Wasm 核心引擎（約 15 KB）**：
  - 使用單一線性記憶體緩衝區（16 bytes header + 每格 1 byte bitfield），由 Svelte 直接透過 `Uint8Array` / `DataView` 讀取。
  - 首擊保證安全（盡量保護 3×3 範圍）。
  - 採用疊代式 stack flood-fill 避免遞迴爆棧。
  - 支援 `ms_init`、`ms_reveal`、`ms_toggle_flag`、`ms_chord`（點擊已開數字快速展開）。
- **Svelte 5 前端介面**：
  - 支援初級（9×9 / 10 雷）、中級（16×16 / 40 雷）、高級（30×16 / 99 雷）。
  - 支援右鍵插旗、手機/觸控友善的插旗模式切換、計時器與剩餘地雷數。

## 執行與建置指令

### 1. 測試與編譯 Blood 引擎

需安裝 Blood（v0.0.30+）、Clang 16+ 與 `wasm-ld`（Ubuntu 可安裝 `lld`）。

```bash
cd blood
blood check
blood test
blood build minesweeper.main --target wasm32-unknown-unknown --emit cdylib -o ../web/public/minesweeper.wasm
```

### 2. 啟動 Svelte 前端

```bash
cd web
npm install
npm run dev
```

或者建置靜態版本並預覽：

```bash
cd web
npm run build
npm run preview
```
