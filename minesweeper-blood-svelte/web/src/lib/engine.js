// JavaScript bridge for the Blood WebAssembly Minesweeper engine.
// Matches the binary state layout defined in blood/main.blood.

export const HEADER_SIZE = 16;
export const BUFFER_SIZE = 1024; // Fits up to 30x30 boards with room to spare

export const STATUS_READY = 0;
export const STATUS_PLAYING = 1;
export const STATUS_WON = 2;
export const STATUS_LOST = 3;

export const MASK_COUNT = 0x0f;
export const FLAG_MINE = 0x10;
export const FLAG_REVEALED = 0x20;
export const FLAG_FLAGGED = 0x40;
export const FLAG_EXPLODED = 0x80;

export const PRESETS = [
  { id: 'beginner', label: '初級', width: 9, height: 9, mines: 10 },
  { id: 'intermediate', label: '中級', width: 16, height: 16, mines: 40 },
  { id: 'expert', label: '高級', width: 30, height: 16, mines: 99 }
];

export class BloodMinesweeper {
  /** @type {WebAssembly.Exports} */
  #exports;
  /** @type {number} */
  #ptr;
  /** @type {number} */
  #size;

  /**
   * @param {WebAssembly.Exports} exports
   * @param {number} ptr
   * @param {number} size
   */
  constructor(exports, ptr, size) {
    this.#exports = exports;
    this.#ptr = ptr;
    this.#size = size;
  }

  /**
   * Loads and instantiates `/minesweeper.wasm` compiled from Blood.
   * @param {string} url
   */
  static async load(url = '/minesweeper.wasm') {
    const response = await fetch(url);
    if (!response.ok) {
      throw new Error(`無法載入 Blood Wasm 模組 (${response.status} ${response.statusText})`);
    }
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes, {});
    const exports = instance.exports;

    if (typeof exports.__wasm_call_ctors === 'function') {
      exports.__wasm_call_ctors();
    }

    const ptr = typeof exports.blood_alloc === 'function'
      ? (exports.blood_alloc(BUFFER_SIZE, 16) >>> 0)
      : 0;
    if (!ptr) {
      throw new Error('Blood Wasm 記憶體配置失敗');
    }

    return new BloodMinesweeper(exports, ptr, BUFFER_SIZE);
  }

  get version() {
    return this.#exports.ms_version() >>> 0;
  }

  /**
   * @param {number} width
   * @param {number} height
   * @param {number} mines
   * @param {number} [seed]
   */
  init(width, height, mines, seed) {
    const rngSeed = (seed ?? ((Date.now() ^ Math.floor(Math.random() * 0xffffffff)) >>> 0)) || 0x12345678;
    const rc = this.#exports.ms_init(this.#ptr, this.#size, width, height, mines, rngSeed);
    if (rc !== 0) {
      throw new Error(`ms_init 失敗 (錯誤碼: ${rc})`);
    }
    return this.snapshot();
  }

  /** @param {number} x @param {number} y */
  reveal(x, y) {
    this.#exports.ms_reveal(this.#ptr, this.#size, x, y);
    return this.snapshot();
  }

  /** @param {number} x @param {number} y */
  toggleFlag(x, y) {
    this.#exports.ms_toggle_flag(this.#ptr, this.#size, x, y);
    return this.snapshot();
  }

  /** @param {number} x @param {number} y */
  chord(x, y) {
    this.#exports.ms_chord(this.#ptr, this.#size, x, y);
    return this.snapshot();
  }

  /** Reads the latest board snapshot directly from Wasm linear memory. */
  snapshot() {
    const memory = /** @type {WebAssembly.Memory} */ (this.#exports.memory);
    const view = new Uint8Array(memory.buffer, this.#ptr, this.#size);
    const dv = new DataView(memory.buffer, this.#ptr, this.#size);

    const width = view[0];
    const height = view[1];
    const mines = dv.getUint16(2, true);
    const status = view[4];
    const flags = dv.getUint16(6, true);
    const revealed = dv.getUint16(8, true);
    const total = width * height;

    const cells = new Array(total);
    for (let i = 0; i < total; i++) {
      const b = view[HEADER_SIZE + i];
      cells[i] = {
        index: i,
        x: i % width,
        y: Math.floor(i / width),
        count: b & MASK_COUNT,
        mine: (b & FLAG_MINE) !== 0,
        revealed: (b & FLAG_REVEALED) !== 0,
        flagged: (b & FLAG_FLAGGED) !== 0,
        exploded: (b & FLAG_EXPLODED) !== 0
      };
    }

    return { width, height, mines, status, flags, revealed, cells };
  }

  dispose() {
    if (this.#ptr && typeof this.#exports.blood_free === 'function') {
      this.#exports.blood_free(this.#ptr, this.#size);
      this.#ptr = 0;
    }
  }
}
