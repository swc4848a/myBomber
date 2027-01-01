<script>
  import { onMount, onDestroy } from 'svelte';
  import {
    BloodMinesweeper,
    PRESETS,
    STATUS_READY,
    STATUS_PLAYING,
    STATUS_WON,
    STATUS_LOST
  } from './lib/engine.js';

  const NUMBER_COLORS = [
    '',
    '#38bdf8', // 1
    '#4ade80', // 2
    '#f87171', // 3
    '#818cf8', // 4
    '#fb923c', // 5
    '#2dd4bf', // 6
    '#e2e8f0', // 7
    '#94a3b8'  // 8
  ];

  let engine = $state(null);
  let loadError = $state('');
  let activePreset = $state(PRESETS[0]);
  let board = $state(null);
  let flagMode = $state(false);
  let elapsed = $state(0);
  let timerId = null;

  const remainingMines = $derived(board ? board.mines - board.flags : 0);
  const statusFace = $derived(
    !board
      ? '⏳'
      : board.status === STATUS_WON
        ? '😎'
        : board.status === STATUS_LOST
          ? '💥'
          : board.status === STATUS_PLAYING
            ? '🙂'
            : '🙂'
  );
  const statusLabel = $derived(
    !board
      ? '載入中...'
      : board.status === STATUS_WON
        ? '恭喜過關！'
        : board.status === STATUS_LOST
          ? '踩到地雷了！'
          : board.status === STATUS_PLAYING
            ? '遊戲進行中'
            : '點擊任一格開始'
  );

  function stopTimer() {
    if (timerId !== null) {
      clearInterval(timerId);
      timerId = null;
    }
  }

  function startTimer() {
    if (timerId !== null) return;
    timerId = setInterval(() => {
      elapsed += 1;
    }, 1000);
  }

  function syncTimer(status) {
    if (status === STATUS_PLAYING) {
      startTimer();
    } else {
      stopTimer();
    }
  }

  function newGame(preset = activePreset) {
    if (!engine) return;
    stopTimer();
    elapsed = 0;
    activePreset = preset;
    board = engine.init(preset.width, preset.height, preset.mines);
  }

  function handleCellClick(cell) {
    if (!engine || !board) return;
    if (board.status === STATUS_WON || board.status === STATUS_LOST) return;

    if (cell.revealed) {
      if (cell.count > 0) {
        board = engine.chord(cell.x, cell.y);
        syncTimer(board.status);
      }
      return;
    }

    if (flagMode) {
      board = engine.toggleFlag(cell.x, cell.y);
      return;
    }

    if (cell.flagged) return;
    board = engine.reveal(cell.x, cell.y);
    syncTimer(board.status);
  }

  function handleCellRightClick(event, cell) {
    event.preventDefault();
    if (!engine || !board) return;
    if (board.status === STATUS_WON || board.status === STATUS_LOST) return;
    if (cell.revealed) return;
    board = engine.toggleFlag(cell.x, cell.y);
  }

  function formatCounter(n) {
    const clamped = Math.max(-99, Math.min(999, n));
    if (clamped < 0) return '-' + String(Math.abs(clamped)).padStart(2, '0');
    return String(clamped).padStart(3, '0');
  }

  onMount(async () => {
    try {
      engine = await BloodMinesweeper.load('/minesweeper.wasm');
      newGame(PRESETS[0]);
    } catch (err) {
      loadError = err instanceof Error ? err.message : String(err);
    }
  });

  onDestroy(() => {
    stopTimer();
    engine?.dispose();
  });
</script>

<main class="shell">
  <header class="hero">
    <div class="badge">
      <span class="dot"></span>
      Blood Wasm + Svelte 5
    </div>
    <h1>踏地雷 Minesweeper</h1>
    <p class="subtitle">遊戲引擎以 Blood 語言編譯為 WebAssembly，前端介面由 Svelte 5 驅動</p>
  </header>

  {#if loadError}
    <div class="error-card" role="alert">
      <strong>載入失敗：</strong>{loadError}
    </div>
  {:else if !board}
    <div class="loading">正在載入 Blood WebAssembly 引擎...</div>
  {:else}
    <section class="panel">
      <div class="controls-row">
        <div class="presets" role="group" aria-label="難度選擇">
          {#each PRESETS as preset (preset.id)}
            <button
              type="button"
              class="pill"
              class:active={activePreset.id === preset.id}
              onclick={() => newGame(preset)}
            >
              {preset.label} ({preset.width}×{preset.height})
            </button>
          {/each}
        </div>

        <button
          type="button"
          class="pill mode-toggle"
          class:active={flagMode}
          onclick={() => (flagMode = !flagMode)}
          aria-pressed={flagMode}
          title="切換插旗模式（方便觸控操作）"
        >
          {flagMode ? '🚩 插旗模式' : '⛏️ 開格模式'}
        </button>
      </div>

      <div class="hud">
        <div class="counter" aria-label="剩餘地雷數">
          <span class="counter-icon">💣</span>
          <span class="counter-val">{formatCounter(remainingMines)}</span>
        </div>

        <button
          type="button"
          class="reset-btn"
          onclick={() => newGame(activePreset)}
          aria-label="重新開始"
          title="重新開始"
        >
          <span class="face">{statusFace}</span>
        </button>

        <div class="counter" aria-label="計時">
          <span class="counter-icon">⏱️</span>
          <span class="counter-val">{formatCounter(elapsed)}</span>
        </div>
      </div>

      <div class="board-wrap">
        <div
          class="board"
          style="--cols: {board.width};"
          role="grid"
          aria-label="踏地雷棋盤"
        >
          {#each board.cells as cell (cell.index)}
            <button
              type="button"
              class="cell"
              class:revealed={cell.revealed}
              class:flagged={!cell.revealed && cell.flagged}
              class:exploded={cell.exploded}
              class:wrong-flag={board.status === STATUS_LOST && cell.flagged && !cell.mine}
              style:color={cell.revealed && !cell.mine && cell.count > 0 ? NUMBER_COLORS[cell.count] : undefined}
              onclick={() => handleCellClick(cell)}
              oncontextmenu={(e) => handleCellRightClick(e, cell)}
              aria-label={`格子 (${cell.x + 1}, ${cell.y + 1})`}
            >
              {#if cell.exploded}
                💣
              {:else if board.status === STATUS_LOST && cell.flagged && !cell.mine}
                ✕
              {:else if cell.flagged}
                🚩
              {:else if cell.revealed}
                {#if cell.mine}
                  💣
                {:else if cell.count > 0}
                  {cell.count}
                {/if}
              {/if}
            </button>
          {/each}
        </div>
      </div>

      <footer class="status-bar" class:won={board.status === STATUS_WON} class:lost={board.status === STATUS_LOST}>
        <span>{statusLabel}</span>
        <span class="hint">左鍵開格 · 右鍵插旗 · 點已開數字可快速展開</span>
      </footer>
    </section>
  {/if}
</main>

<style>
  .shell {
    width: 100%;
    max-width: 1120px;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 20px;
  }

  .hero {
    text-align: center;
  }

  .badge {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    padding: 4px 12px;
    border-radius: 999px;
    font-size: 12px;
    font-weight: 600;
    letter-spacing: 0.04em;
    color: #fca5a5;
    background: var(--accent-soft);
    border: 1px solid rgba(239, 68, 68, 0.35);
    margin-bottom: 10px;
  }

  .dot {
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: var(--accent);
    box-shadow: 0 0 10px var(--accent);
  }

  h1 {
    margin: 0;
    font-size: clamp(1.75rem, 3vw, 2.3rem);
    letter-spacing: -0.02em;
  }

  .subtitle {
    margin: 6px 0 0;
    font-size: 14px;
    color: var(--text-muted);
  }

  .panel {
    width: fit-content;
    max-width: 100%;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 16px;
    padding: 18px;
    box-shadow: 0 24px 60px rgba(0, 0, 0, 0.45);
    display: flex;
    flex-direction: column;
    gap: 14px;
  }

  .controls-row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 10px;
  }

  .presets {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .pill {
    border: 1px solid var(--border);
    background: var(--surface-elevated);
    color: var(--text-muted);
    padding: 6px 12px;
    border-radius: 999px;
    font-size: 13px;
    font-weight: 500;
    transition: all 0.14s ease;
  }

  .pill:hover {
    color: var(--text);
    border-color: #475569;
  }

  .pill.active {
    background: var(--accent);
    border-color: var(--accent);
    color: #fff;
  }

  .mode-toggle.active {
    background: #d97706;
    border-color: #d97706;
  }

  .hud {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    padding: 10px 14px;
    background: var(--cell-open);
    border: 1px solid var(--border);
    border-radius: 12px;
  }

  .counter {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    font-family: var(--font-mono);
    font-size: 20px;
    font-weight: 700;
    color: #f87171;
    min-width: 82px;
  }

  .counter:last-child {
    justify-content: flex-end;
    color: #38bdf8;
  }

  .counter-icon {
    font-size: 16px;
  }

  .reset-btn {
    width: 44px;
    height: 44px;
    border-radius: 10px;
    border: 1px solid var(--border);
    background: var(--surface-elevated);
    display: inline-flex;
    align-items: center;
    justify-content: center;
    font-size: 22px;
    transition: transform 0.1s ease, background 0.12s ease;
  }

  .reset-btn:hover {
    background: #334155;
  }

  .reset-btn:active {
    transform: scale(0.94);
  }

  .board-wrap {
    overflow-x: auto;
    max-width: 100%;
    padding: 6px;
    border-radius: 10px;
    background: var(--cell-open);
    border: 1px solid var(--border);
  }

  .board {
    display: grid;
    grid-template-columns: repeat(var(--cols), 32px);
    gap: 3px;
    margin: 0 auto;
    width: fit-content;
    user-select: none;
  }

  .cell {
    width: 32px;
    height: 32px;
    border: none;
    border-radius: 5px;
    padding: 0;
    background: var(--cell-hidden);
    box-shadow: inset 0 2px 0 rgba(255, 255, 255, 0.1), inset 0 -2px 0 rgba(0, 0, 0, 0.28);
    font-family: var(--font-mono);
    font-size: 15px;
    font-weight: 800;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    transition: background 0.08s ease;
  }

  .cell:hover:not(.revealed) {
    background: var(--cell-hidden-hover);
  }

  .cell.revealed {
    background: #162033;
    box-shadow: inset 0 0 0 1px rgba(148, 163, 184, 0.12);
    cursor: default;
  }

  .cell.exploded {
    background: var(--cell-exploded);
    box-shadow: 0 0 0 1px #ef4444;
  }

  .cell.wrong-flag {
    background: #7f1d1d;
    color: #fca5a5;
  }

  .status-bar {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    font-size: 13px;
    color: var(--text-muted);
    padding: 0 4px;
  }

  .status-bar.won {
    color: var(--ok);
    font-weight: 600;
  }

  .status-bar.lost {
    color: #f87171;
    font-weight: 600;
  }

  .hint {
    font-size: 12px;
    opacity: 0.85;
  }

  .error-card,
  .loading {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 12px;
    padding: 20px 24px;
    font-size: 14px;
  }

  .error-card {
    border-color: rgba(239, 68, 68, 0.5);
    color: #fca5a5;
  }
</style>
