function enableClicks() {
  document.querySelector("#board").
    addEventListener("click", function (e) {
      const myTurnFlag = document.getElementById("my-turn-flag");
      if (!myTurnFlag || myTurnFlag.dataset.myTurn !== "true") return;
      const hex = e.target.closest(".hex");
      if (!hex || !hex.classList.contains("selectable")) {
        return;
      }
      console.log("Click target: " + hex.id);
      e.preventDefault();
      const parts = hex.id.split("-");
      document.getElementById("build_row").value = parts[2];
      document.getElementById("build_col").value = parts[3];
      document.getElementById("action_submit").click();
    });
}

function unmarkAvailableCells() {
  document.querySelectorAll(".hex").forEach(c => {
    c.classList.remove("selectable");
    c.classList.remove("selected");
  });
}

function prepForMove() {
  unmarkAvailableCells();
  // All viewers see selectable/selected hexes so observers can follow the
  // active player's move; clicking is gated to the current player in enableClicks.
  const actionEl = document.getElementById("current-action");
  if (!actionEl) return;

  // A new non-mandatory action on my turn means I activated a tile: zoom back out to see the whole
  // board. Not on others' turns, so watchers keep their pan/zoom.
  const type = actionEl.dataset.type;
  const myTurn = document.getElementById("my-turn-flag")?.dataset.myTurn === "true";
  if (myTurn && type && type !== "mandatory" && type !== window.lastActionType) {
    document.getElementById("board-viewport")?.dispatchEvent(new CustomEvent("board-fit"));
  }
  window.lastActionType = type;

  const buildable = JSON.parse(actionEl.dataset.buildable || "[]");
  buildable.forEach(([r, c]) => {
    document.getElementById(`map-cell-${r}-${c}`)?.classList.add("selectable");
  });

  if (actionEl.dataset.from) {
    const parts = actionEl.dataset.from.replace(/[\[\] ]/g, "").split(",");
    document.getElementById(`map-cell-${parts[0].trim()}-${parts[1].trim()}`)?.classList.add("selected");
  }

  if (actionEl.dataset.type === "cityhall") {
    const clusters = JSON.parse(actionEl.dataset.clusters || "{}");
    buildable.forEach(([r, c]) => {
      const hex = document.getElementById(`map-cell-${r}-${c}`);
      if (!hex) return;
      hex.addEventListener("mouseenter", () => {
        const key = `${r},${c}`;
        (clusters[key] || []).forEach(([hr, hc]) => {
          document.getElementById(`map-cell-${hr}-${hc}`)?.classList.add("city-hall-preview");
        });
      });
      hex.addEventListener("mouseleave", () => {
        document.querySelectorAll(".city-hall-preview").forEach(el => el.classList.remove("city-hall-preview"));
      });
    });
  }
}

// The pull-tab swaps the sidebars with the Island. The tab itself is re-rendered by broadcasts,
// so listen on the document.
function initIslandTab() {
  function toggle() {
    const area = document.getElementById("game-area");
    const tab = document.getElementById("island-tab");
    if (!area || !tab) return;
    const on = area.classList.toggle("island-view");
    tab.setAttribute("aria-pressed", on);
    document.getElementById("board-viewport")?.dispatchEvent(new CustomEvent("island-view", { detail: { on } }));
  }
  document.addEventListener("click", (e) => { if (e.target.closest("#island-tab")) toggle(); });
  document.addEventListener("keydown", (e) => {
    if (e.key.toLowerCase() === "i" && !e.ctrlKey && !e.metaKey && !e.altKey && !/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) toggle();
  });
}

function initBoardZoom() {
  const viewport = document.getElementById("board-viewport");
  const board = document.getElementById("board");
  if (!viewport || !board) return;

  let scale = 1, tx = 0, ty = 0, minScale = 0.2;
  const pad = 12, padTop = 4, edge = 5; // edge: screen-px margin past the right/bottom of the map when panned

  function applyTransform() {
    board.style.transform = `translate(${tx}px, ${ty}px) scale(${scale})`;
  }

  // The viewport spans the whole game area (the Island sits under the sidebars); `main` is the
  // part the map itself is fitted to.
  const main = viewport.parentElement;

  // Map plus Island, unscaled.
  function extentWidth() {
    const island = document.getElementById("island");
    return island ? island.offsetLeft + island.offsetWidth : board.offsetWidth;
  }

  function clampTranslation(newTx, newTy, newScale) {
    const vpW = viewport.clientWidth;
    const vpH = viewport.clientHeight;
    const mapW = board.offsetWidth * newScale;
    const scaledW = extentWidth() * newScale;
    const scaledH = Math.max(board.offsetHeight, board.scrollHeight) * newScale; // scrollHeight includes hexes overflowing the board
    // A map narrower than its column is centred in it; wider, pan within map + Island.
    const clampedTx = mapW < main.clientWidth
      ? (main.clientWidth - mapW) / 2
      : Math.min(0, Math.max(Math.min(vpW - scaledW, main.clientWidth - mapW) - edge, newTx)); // map's right edge may reach main's right edge
    const clampedTy = scaledH >= vpH
      ? Math.min(0, Math.max(vpH - scaledH - edge, newTy))
      : padTop;
    return [clampedTx, clampedTy];
  }

  function fitBoard() {
    const mainW = main.clientWidth;
    const vpH = viewport.clientHeight;
    const bW = board.offsetWidth;
    const bH = board.offsetHeight;
    if (!bW || !bH) return;
    scale = Math.min((mainW - pad * 2) / bW, (vpH - padTop - pad) / bH);
    minScale = scale;
    [tx, ty] = clampTranslation(0, 0, scale);
    applyTransform();
  }

  // Island view: the sidebars slide left and uncover the Island, so centre it in the strip
  // they left free. Leaving restores wherever the map was.
  let mapView = null;
  viewport.addEventListener("island-view", (e) => {
    const island = document.getElementById("island");
    if (!island) return;
    board.style.transition = "transform 0.35s ease";
    setTimeout(() => { board.style.transition = ""; }, 400);
    if (e.detail.on) {
      mapView = { tx, ty, scale };
      const vp = viewport.getBoundingClientRect();
      const box = island.getBoundingClientRect();
      const stripCentre = (viewport.clientWidth + (viewport.clientWidth - main.clientWidth)) / 2;
      const [cx, cy] = [(box.left - vp.left - tx + box.width / 2) / scale, (box.top - vp.top - ty + box.height / 2) / scale];
      // Portrait: no sidebars to slide away, the Island is off to the right, so zoom to fit it.
      if (main.clientWidth >= viewport.clientWidth - 1) {
        scale = Math.min(5, 0.9 * Math.min(viewport.clientWidth / (box.width / scale), viewport.clientHeight / (box.height / scale)));
      }
      [tx, ty] = clampTranslation(stripCentre - cx * scale, viewport.clientHeight / 2 - cy * scale, scale);
    } else if (mapView) {
      ({ scale } = mapView);
      [tx, ty] = clampTranslation(mapView.tx, mapView.ty, scale);
    }
    applyTransform();
  });

  // Zoom to newScale keeping viewport point (cx, cy) fixed.
  function zoomAt(cx, cy, newScale) {
    newScale = Math.max(minScale, Math.min(5, newScale));
    const newTx = cx - (newScale / scale) * (cx - tx);
    const newTy = cy - (newScale / scale) * (cy - ty);
    [tx, ty] = clampTranslation(newTx, newTy, newScale);
    scale = newScale;
    applyTransform();
  }

  // Pointer events cover mouse, touch and pen. One pointer pans, two pinch-zoom.
  const pointers = new Map();
  let dragging = false, hasDragged = false, dragX = 0, dragY = 0, startX = 0, startY = 0;
  let lastType = "mouse", pinchDist = 0;
  const spread = () => { const [a, b] = [...pointers.values()]; return Math.hypot(a.x - b.x, a.y - b.y); };

  viewport.addEventListener("pointerdown", (e) => {
    if (e.pointerType === "mouse" && e.button !== 0) return;
    lastType = e.pointerType;
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.size === 2) { pinchDist = spread(); hasDragged = true; return; }
    dragging = true;
    hasDragged = false;
    dragX = startX = e.clientX;
    dragY = startY = e.clientY;
    if (e.pointerType === "mouse") {
      viewport.classList.add("grabbing");
      e.preventDefault();
    }
  });

  window.addEventListener("pointermove", (e) => {
    const p = pointers.get(e.pointerId);
    if (!p) return;
    p.x = e.clientX;
    p.y = e.clientY;
    if (pointers.size === 2) {
      const d = spread();
      const [a, b] = [...pointers.values()];
      const rect = viewport.getBoundingClientRect();
      if (pinchDist) zoomAt((a.x + b.x) / 2 - rect.left, (a.y + b.y) / 2 - rect.top, scale * d / pinchDist);
      pinchDist = d;
      return;
    }
    if (!dragging) return;
    const dx = e.clientX - dragX;
    const dy = e.clientY - dragY;
    dragX = e.clientX;
    dragY = e.clientY;
    // Cumulative distance since pointerdown; touch gets more slack so a shaky tap is still a tap.
    if (Math.hypot(e.clientX - startX, e.clientY - startY) > (e.pointerType === "touch" ? 8 : 2)) hasDragged = true;
    if (hasDragged) {
      [tx, ty] = clampTranslation(tx + dx, ty + dy, scale);
      applyTransform();
    }
  });

  const endPointer = (e) => {
    pointers.delete(e.pointerId);
    dragging = false;
    pinchDist = 0;
    viewport.classList.remove("grabbing");
  };
  window.addEventListener("pointerup", endPointer);
  window.addEventListener("pointercancel", endPointer);

  // Suppress hex clicks that are actually the end of a drag; on touch, a tap while fully
  // zoomed out zooms in instead of placing a piece.
  // Capture phase ensures this runs before enableClicks()'s listener.
  viewport.addEventListener("click", (e) => {
    if (hasDragged) {
      e.stopPropagation();
      hasDragged = false;
    } else if (lastType !== "mouse" && scale <= minScale + 0.001) {
      e.stopPropagation();
      const rect = viewport.getBoundingClientRect();
      zoomAt(e.clientX - rect.left, e.clientY - rect.top, Math.min(5, minScale * 2.5));
    }
  }, true);

  viewport.addEventListener("wheel", (e) => {
    e.preventDefault();
    const rect = viewport.getBoundingClientRect();
    zoomAt(e.clientX - rect.left, e.clientY - rect.top, scale * (e.deltaY < 0 ? 1.1 : 1 / 1.1));
  }, { passive: false });

  // prepForMove asks for a reset when a tile is activated.
  viewport.addEventListener("board-fit", () => {
    board.style.transition = "transform 0.35s ease";
    setTimeout(() => { board.style.transition = ""; }, 400);
    fitBoard();
  });

  fitBoard();
  // On first load (especially via Turbo nav), the sync fitBoard call above
  // can read viewport dimensions before layout has fully settled. Re-fit
  // after the next frame to pick up correct measurements.
  requestAnimationFrame(fitBoard);
  new ResizeObserver(fitBoard).observe(viewport);
}

// Re-mark selectable hexes after Turbo Stream updates. Turbo renders a stream only after the next
// frame, which a busy browser may delay past any fixed timer, so start the timer once the stream
// has rendered. The 50ms debounce ensures prepForMove runs once after all streams have settled.
var prepDebounceTimer = null;
document.addEventListener("turbo:before-stream-render", (e) => {
  const render = e.detail.render;
  e.detail.render = async (stream) => {
    await render(stream);
    clearTimeout(prepDebounceTimer);
    prepDebounceTimer = setTimeout(prepForMove, 50);
  };
});

function initSoundTriggers() {
  SoundManager.init();

  // Mute toggle
  document.getElementById("mute-btn")?.addEventListener("click", () => {
    const nowMuted = SoundManager.toggleMute();
    const btn = document.getElementById("mute-btn");
    if (btn) {
      btn.innerHTML = nowMuted ? "&#128264;" : "&#128266;";
      btn.classList.toggle("muted", nowMuted);
    }
  });

  // Volume slider
  document.getElementById("volume-slider")?.addEventListener("input", (e) => {
    SoundManager.setVolume(e.target.value);
  });

  // Restore volume control UI state from localStorage
  const slider  = document.getElementById("volume-slider");
  const muteBtn = document.getElementById("mute-btn");
  if (slider) slider.value = SoundManager.getVolume();
  if (muteBtn) {
    muteBtn.innerHTML = SoundManager.isMuted() ? "&#128264;" : "&#128266;";
    muteBtn.classList.toggle("muted", SoundManager.isMuted());
  }
}

// prepare for the first move
prepForMove();
// set up click targets
enableClicks();
// set up board zoom
initBoardZoom();
if (!window.islandTabBound) { window.islandTabBound = true; initIslandTab(); }
// set up sound triggers
initSoundTriggers();

// The hover text of tiles, hexes, goals and scores, in one fixed popup that nothing can clip.
// Mouse, or a pen that hovers: shown beside the item while over it.
// Touch, or a pen that doesn't: a long press reads anything; a tap also reads items it can't act on.
function initTilePopup() {
  const LONG_PRESS_MS = 450;
  let popup, hovered, timer, startX, startY;
  let penHovers = false, touchLike = false, pressing = false, longPressed = false;

  const itemAt = (target) => {
    const item = target.closest?.(".hex, .player-tile, .goal-item, .score-container");
    return item?.querySelector(".tile-tooltip, .goal-tooltip, .score-breakdown") ? item : null;
  };
  const hide = () => popup?.classList.remove("show");
  const show = (item, beside) => {
    if (!popup) {
      popup = document.createElement("div");
      popup.className = "tile-popup";
    }
    if (!popup.isConnected) document.body.appendChild(popup); // Turbo visits replace the body
    popup.innerHTML = item.querySelector(".tile-tooltip, .goal-tooltip, .score-breakdown").innerHTML;
    popup.style.left = popup.style.top = "";
    popup.classList.add("show");
    if (!beside) return; // top of the screen, clear of the finger
    const r = item.getBoundingClientRect(), w = popup.offsetWidth, h = popup.offsetHeight;
    const x = Math.max(w / 2 + 6, Math.min(innerWidth - w / 2 - 6, r.left + r.width / 2));
    const y = r.bottom + 6 + h <= innerHeight ? r.bottom + 6 : Math.max(6, r.top - 6 - h);
    popup.style.left = `${x}px`;
    popup.style.top = `${y}px`;
  };

  document.addEventListener("pointerover", (e) => {
    if (e.pointerType === "touch" || e.buttons) return;
    const item = itemAt(e.target);
    if (item === hovered) return;
    hovered = item;
    item ? show(item, true) : hide();
  });
  document.addEventListener("pointerout", (e) => {
    if (e.pointerType === "touch" || e.relatedTarget) return;
    hovered = null; // left the window, or the pen was lifted away
    hide();
  });

  document.addEventListener("pointerdown", (e) => {
    clearTimeout(timer);
    hide();
    touchLike = e.pointerType === "touch" || (e.pointerType === "pen" && !penHovers);
    longPressed = false;
    const item = touchLike && e.isPrimary ? itemAt(e.target) : null;
    pressing = !!item;
    if (!item) return;
    startX = e.clientX;
    startY = e.clientY;
    timer = setTimeout(() => { longPressed = true; show(item); }, LONG_PRESS_MS);
  }, true);
  document.addEventListener("pointermove", (e) => {
    if (e.pointerType === "pen" && !e.buttons) penHovers = true; // only a hovering pen moves without contact
    if (pressing && Math.hypot(e.clientX - startX, e.clientY - startY) > 8) clearTimeout(timer);
  });
  document.addEventListener("pointerup", () => clearTimeout(timer));
  document.addEventListener("pointercancel", () => clearTimeout(timer));
  document.addEventListener("contextmenu", (e) => { if (pressing) e.preventDefault(); });

  // Capture phase: the click that ends a long press must not select the tile or build on the hex.
  document.addEventListener("click", (e) => {
    if (!longPressed) return;
    longPressed = false;
    e.preventDefault();
    e.stopPropagation();
  }, true);
  document.addEventListener("click", (e) => {
    if (!touchLike || e.target.closest("button, .player-tile-popup, .hex.selectable")) return;
    const item = itemAt(e.target);
    if (item) show(item);
  });
}
if (!window.tilePopupBound) { window.tilePopupBound = true; initTilePopup(); }

// Phones: the log and chat are a slide-in panel. 💬 toggles it; a tap outside closes it.
// Listen on the document: the top bar and panel are re-rendered by Turbo visits and broadcasts.
function initLogToggle() {
  document.addEventListener("click", (e) => {
    const area = document.getElementById("game-area");
    if (!area) return;
    if (e.target.closest("#log-toggle")) {
      const open = area.classList.toggle("log-open");
      if (open) document.getElementById("log-chat")?.dispatchEvent(new CustomEvent("log-opened"));
    } else if (area.classList.contains("log-open") && !e.target.closest("#log-chat")) {
      area.classList.remove("log-open");
    }
  });
}
if (!window.logToggleBound) { window.logToggleBound = true; initLogToggle(); }
