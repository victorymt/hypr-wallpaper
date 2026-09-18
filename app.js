(() => {
  "use strict";

  const $ = (id) => document.getElementById(id);
  const images = window.wallpapers;
  const defaults = { animations: true, dim: 72, size: 144, speed: 220, accent: "mint" };
  const palette = { mint: "#bce6cb", ice: "#abd6ef", rose: "#f1bdca" };
  const storageKey = "hypr-wallpaper-preview";
  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
  let saved = {};
  try { saved = JSON.parse(localStorage.getItem(storageKey) || "{}"); } catch { /* Storage is optional for a file-based preview. */ }
  const settings = { ...defaults, ...(saved?.settings || {}) };
  let favorites = new Set(Array.isArray(saved?.favorites) ? saved.favorites : []);
  let selected = images.find((item) => item.id === saved?.selected) || images[2];
  let applied = images.find((item) => item.id === saved?.applied) || images[0];
  let visible = [...images];
  let favoritesOnly = false;
  let request = 0;
  let loadedId = null;
  let activeImage = 0;
  let applying = false;
  let closingTimer;
  let toastTimer;
  let previousSelectionId = selected?.id;
  const layers = [$("preview-a"), $("preview-b")];
  const thumbnailStrip = $("thumbnails");
  let wavePointerX = null;
  let waveFrame = 0;

  function icons() { lucide.createIcons({ attrs: { "aria-hidden": "true" } }); }
  function save() {
    try { localStorage.setItem(storageKey, JSON.stringify({ settings, favorites: [...favorites], selected: selected?.id, applied: applied.id })); } catch { /* The UI remains usable without persistence. */ }
  }
  function duration() { return settings.animations && !reducedMotion.matches ? settings.speed : 0; }
  function toast(message) {
    clearTimeout(toastTimer);
    $("toast").querySelector("span").textContent = message;
    $("toast").hidden = false;
    toastTimer = setTimeout(() => { $("toast").hidden = true; }, 2600);
  }
  function syncSettings() {
    settings.dim = Math.min(90, Math.max(30, Number(settings.dim) || defaults.dim));
    settings.size = Math.min(192, Math.max(96, Number(settings.size) || defaults.size));
    settings.speed = Math.min(500, Math.max(100, Number(settings.speed) || defaults.speed));
    if (!palette[settings.accent]) settings.accent = defaults.accent;
    const root = document.documentElement;
    root.style.setProperty("--dim", settings.dim / 100);
    root.style.setProperty("--thumbnail-height", `${settings.size}px`);
    root.style.setProperty("--duration", `${settings.speed}ms`);
    root.style.setProperty("--accent", palette[settings.accent]);
    root.classList.toggle("no-animation", !settings.animations);
    $("animations").checked = !!settings.animations;
    $("dim").value = settings.dim;
    $("dim-value").textContent = `${settings.dim}%`;
    $("thumbnail-size").value = settings.size;
    $("size-value").textContent = settings.size;
    $("speed").value = settings.speed;
    $("speed-value").textContent = `${settings.speed} ms`;
    document.querySelectorAll(".swatch").forEach((button) => {
      const on = button.dataset.color === settings.accent;
      button.classList.toggle("selected", on);
      button.setAttribute("aria-pressed", String(on));
    });
    if (!duration()) resetThumbnailWave();
    else scheduleThumbnailWave();
    save();
  }
  function syncApplyButton() {
    const button = $("apply-button");
    const current = selected?.id === applied.id;
    button.disabled = applying || !selected || loadedId !== selected.id || current;
    button.classList.toggle("applying", applying);
    button.innerHTML = `<i data-lucide="${applying ? "loader-circle" : "check"}"></i><span>${applying ? "正在应用" : current ? "已应用" : "应用壁纸"}</span>`;
    $("current-badge").hidden = !current;
    const favorite = favorites.has(selected?.id);
    $("favorite-button").setAttribute("aria-pressed", String(favorite));
    $("favorite-button").setAttribute("aria-label", favorite ? "取消收藏" : "收藏图片");
    $("favorite-button").dataset.tooltip = favorite ? "取消收藏" : "收藏图片";
    icons();
  }
  function fitPreview() {
    if (!selected) return;
    const stage = document.querySelector(".stage");
    const figure = document.querySelector(".preview-figure");
    const details = document.querySelector(".image-details");
    const gap = parseFloat(getComputedStyle(figure).gap);
    const sideSpace = innerWidth <= 600 ? 32 : innerWidth <= 900 ? 120 : 200;
    const maxWidth = Math.min(innerWidth >= 1700 ? 1120 : 980, stage.clientWidth - sideSpace);
    const maxHeight = Math.max(1, stage.clientHeight - details.offsetHeight - gap);
    const ratio = selected.width / selected.height;
    const width = Math.min(maxWidth, maxHeight * ratio);
    figure.style.width = `${Math.max(width, Math.min(360, maxWidth))}px`;
    figure.style.height = `${width / ratio + details.offsetHeight + gap}px`;
  }
  function syncSelection() {
    const index = visible.findIndex((item) => item.id === selected?.id);
    document.querySelectorAll(".thumbnail").forEach((button) => {
      const on = Number(button.dataset.id) === selected?.id;
      button.classList.toggle("selected", on);
      button.setAttribute("aria-selected", String(on));
      button.tabIndex = on ? 0 : -1;
    });
    $("counter").innerHTML = `${String(index + 1).padStart(2, "0")} <span>/ ${String(visible.length).padStart(2, "0")}</span>`;
    $("previous").disabled = index <= 0;
    $("next").disabled = index < 0 || index >= visible.length - 1;
    $("shuffle").disabled = visible.length < 2;
    syncApplyButton();
  }
  async function select(item, scroll = true) {
    if (!item) return;
    const oldIndex = visible.findIndex((entry) => entry.id === selected?.id);
    const nextIndex = visible.findIndex((entry) => entry.id === item.id);
    const direction = nextIndex >= 0 && oldIndex >= 0 && nextIndex < oldIndex ? "swap-back" : "swap-forward";
    selected = item;
    const ticket = ++request;
    $("image-name").textContent = item.name;
    $("image-name").title = item.name;
    $("dimensions").textContent = `${item.width} × ${item.height}`;
    $("file-type").textContent = item.name.split(".").pop();
    $("preview-media").setAttribute("aria-busy", "true");
    $("preview-media").classList.remove("swap-forward", "swap-back");
    void $("preview-media").offsetWidth;
    $("preview-media").classList.add(direction);
    $("image-status").hidden = true;
    const loadingTimer = setTimeout(() => {
      if (ticket === request) {
        $("image-status").innerHTML = '<i data-lucide="loader-circle"></i>';
        $("image-status").hidden = false;
        icons();
      }
    }, 240);
    syncSelection();
    fitPreview();
    if (scroll) document.querySelector(`.thumbnail[data-id="${item.id}"]`)?.scrollIntoView({ block: "nearest", inline: "nearest", behavior: duration() ? "smooth" : "instant" });
    save();
    try {
      // Decode separately so a stale request cannot replace the current preview.
      const decoded = new Image();
      decoded.src = item.src;
      await decoded.decode();
      if (ticket !== request) return;
      const next = 1 - activeImage;
      layers[next].src = item.src;
      layers[next].alt = item.name;
      layers[next].classList.add("visible");
      layers[activeImage].classList.remove("visible");
      layers[activeImage].alt = "";
      activeImage = next;
      loadedId = item.id;
      $("image-status").hidden = true;
      syncApplyButton();
    } catch {
      if (ticket === request) {
        loadedId = null;
        layers.forEach((layer) => layer.classList.remove("visible"));
        $("image-status").textContent = "图片无法加载";
        $("image-status").hidden = false;
        syncApplyButton();
      }
    } finally {
      clearTimeout(loadingTimer);
      if (ticket === request) $("preview-media").setAttribute("aria-busy", "false");
    }
  }
  function renderGallery() {
    resetThumbnailWave();
    const term = $("search").value.trim().toLowerCase();
    visible = images.filter((item) => (!favoritesOnly || favorites.has(item.id)) && item.name.toLowerCase().includes(term));
    const fragment = document.createDocumentFragment();
    visible.forEach((item) => {
      const button = document.createElement("button");
      button.className = "thumbnail";
      button.dataset.id = item.id;
      button.setAttribute("role", "option");
      button.setAttribute("aria-label", item.name);
      const img = document.createElement("img");
      img.src = item.thumb;
      img.alt = "";
      img.draggable = false;
      img.loading = "lazy";
      button.append(img);
      const caption = document.createElement("span");
      caption.className = "thumbnail-caption";
      caption.textContent = item.name;
      button.append(caption);
      const mark = document.createElement("span");
      mark.className = "selection-mark";
      mark.innerHTML = '<i data-lucide="check"></i>';
      button.append(mark);
      if (favorites.has(item.id)) {
        const heart = document.createElement("i");
        heart.dataset.lucide = "heart";
        heart.classList.add("favorite-mark");
        button.append(heart);
      }
      button.addEventListener("click", () => select(item));
      button.addEventListener("contextmenu", (event) => {
        event.preventDefault();
        toggleFavorite(item);
      });
      fragment.append(button);
    });
    $("thumbnails").replaceChildren(fragment);
    const empty = !visible.length;
    $("empty-state").hidden = !empty;
    $("empty-strip").hidden = !empty;
    $("thumbnails").hidden = empty;
    document.querySelector(".preview-figure").hidden = empty;
    document.querySelectorAll(".step").forEach((element) => { element.hidden = empty; });
    $("all-filter").classList.toggle("active", !favoritesOnly);
    $("all-filter").setAttribute("aria-pressed", String(!favoritesOnly));
    $("favorite-filter").setAttribute("aria-pressed", String(favoritesOnly));
    $("total-count").textContent = images.length;
    if (empty) {
      ++request;
      selected = null;
      loadedId = null;
      syncSelection();
    } else select(visible.find((item) => item.id === selected?.id) || visible[0], false);
    icons();
    requestAnimationFrame(syncScroll);
  }
  function move(offset) {
    const index = visible.findIndex((item) => item.id === selected?.id);
    select(visible[index + offset]);
  }
  function toggleFavorite(item = selected) {
    if (!item) return;
    if (favorites.has(item.id)) favorites.delete(item.id); else favorites.add(item.id);
    toast(favorites.has(item.id) ? "已加入收藏" : "已取消收藏");
    save();
    renderGallery();
  }
  function syncScroll() {
    const strip = $("thumbnails");
    $("scroll-left").disabled = strip.scrollLeft <= 1;
    $("scroll-right").disabled = strip.scrollLeft + strip.clientWidth >= strip.scrollWidth - 1;
    scheduleThumbnailWave();
  }
  function resetThumbnailWave() {
    wavePointerX = null;
    cancelAnimationFrame(waveFrame);
    waveFrame = 0;
    for (const button of thumbnailStrip.children) {
      button.style.removeProperty("--wave-lift");
      button.style.removeProperty("--wave-scale");
    }
  }
  function scheduleThumbnailWave() {
    if (wavePointerX === null || !duration() || waveFrame) return;
    waveFrame = requestAnimationFrame(() => {
      waveFrame = 0;
      if (wavePointerX === null || !duration() || $("picker").hidden) return;
      const pointerX = wavePointerX - thumbnailStrip.getBoundingClientRect().left + thumbnailStrip.scrollLeft;
      // Layout coordinates stay fixed while the rendered thumbnails move.
      const wave = Array.from(thumbnailStrip.children, (button) => {
        const width = button.offsetWidth;
        const distance = Math.abs(pointerX - button.offsetLeft - width / 2);
        const progress = Math.min(1, distance / Math.max(1, width * 2.4));
        const influence = (1 + Math.cos(Math.PI * progress)) / 2;
        return { button, lift: influence * Math.min(30, button.offsetHeight * .2), scale: 1 + influence * .025 };
      });
      for (const { button, lift, scale } of wave) {
        button.style.setProperty("--wave-lift", `${lift.toFixed(2)}px`);
        button.style.setProperty("--wave-scale", scale.toFixed(4));
      }
    });
  }
  function trackThumbnailPointer(event) {
    if (event.pointerType === "touch" || !duration()) {
      resetThumbnailWave();
      return;
    }
    wavePointerX = event.clientX;
    scheduleThumbnailWave();
  }
  function openPicker() {
    clearTimeout(closingTimer);
    $("picker").hidden = false;
    $("picker").classList.remove("closing", "entering");
    void $("picker").offsetWidth;
    $("picker").classList.add("entering");
    $("reopen").hidden = true;
    document.querySelector(".thumbnail.selected")?.focus({ preventScroll: true });
    document.querySelector(".thumbnail.selected")?.scrollIntoView({ block: "nearest", inline: "nearest", behavior: "instant" });
  }
  function closePicker() {
    clearTimeout(closingTimer);
    resetThumbnailWave();
    setSettingsOpen(false);
    $("picker").classList.remove("entering");
    $("picker").classList.add("closing");
    closingTimer = setTimeout(() => {
      $("picker").hidden = true;
      $("reopen").hidden = false;
      $("reopen").focus({ preventScroll: true });
    }, duration());
  }
  function setSettingsOpen(open) {
    const panel = $("settings");
    if (open) {
      panel.hidden = false;
      panel.classList.remove("closing");
    } else if (!panel.hidden) {
      panel.classList.add("closing");
      setTimeout(() => {
        if (panel.classList.contains("closing")) panel.hidden = true;
      }, duration());
    }
    $("settings-button").setAttribute("aria-expanded", String(open));
    if (open) $("close-settings").focus();
  }
  async function apply() {
    if ($("apply-button").disabled) return;
    const target = selected;
    applying = true;
    syncApplyButton();
    // This prototype changes only its own backdrop; it never invokes Matugen.
    await new Promise((resolve) => setTimeout(resolve, 850));
    applied = target;
    document.querySelector(".desktop").style.backgroundImage = `url("${target.src}")`;
    applying = false;
    save();
    syncApplyButton();
    toast("壁纸已应用");
    if (selected?.id === target.id && !$("picker").hidden) {
      setTimeout(() => { if (selected?.id === target.id && !$("picker").hidden) closePicker(); }, 350);
    }
  }

  $("search").addEventListener("input", renderGallery);
  $("clear-filters").addEventListener("click", () => { $("search").value = ""; favoritesOnly = false; renderGallery(); });
  $("all-filter").addEventListener("click", () => { favoritesOnly = false; renderGallery(); });
  $("favorite-filter").addEventListener("click", () => { favoritesOnly = !favoritesOnly; renderGallery(); });
  $("previous").addEventListener("click", () => move(-1));
  $("next").addEventListener("click", () => move(1));
  $("shuffle").addEventListener("click", () => {
    const other = visible.filter((item) => item.id !== selected?.id);
    select(other[Math.floor(Math.random() * other.length)]);
  });
  $("thumbnails").addEventListener("scroll", syncScroll, { passive: true });
  thumbnailStrip.addEventListener("pointerenter", trackThumbnailPointer);
  thumbnailStrip.addEventListener("pointermove", trackThumbnailPointer);
  thumbnailStrip.addEventListener("pointerleave", resetThumbnailWave);
  thumbnailStrip.addEventListener("pointercancel", resetThumbnailWave);
  reducedMotion.addEventListener("change", resetThumbnailWave);
  window.addEventListener("blur", resetThumbnailWave);
  document.addEventListener("visibilitychange", () => { if (document.hidden) resetThumbnailWave(); });
  $("thumbnails").addEventListener("wheel", (event) => {
    if (Math.abs(event.deltaX) > Math.abs(event.deltaY)) return;
    event.preventDefault();
    $("thumbnails").scrollLeft += event.deltaY * (event.deltaMode === 1 ? 24 : event.deltaMode === 2 ? 300 : 1);
  }, { passive: false });
  for (const [id, direction] of [["scroll-left", -1], ["scroll-right", 1]]) {
    $(id).addEventListener("click", () => $("thumbnails").scrollBy({ left: direction * $("thumbnails").clientWidth * .65, behavior: duration() ? "smooth" : "instant" }));
  }
  $("apply-button").addEventListener("click", apply);
  $("favorite-button").addEventListener("click", () => toggleFavorite());
  $("close-button").addEventListener("click", closePicker);
  $("reopen").addEventListener("click", openPicker);
  $("settings-button").addEventListener("click", () => setSettingsOpen($("settings").hidden));
  $("close-settings").addEventListener("click", () => { setSettingsOpen(false); $("settings-button").focus(); });
  $("animations").addEventListener("change", (event) => { settings.animations = event.target.checked; syncSettings(); });
  for (const [id, property] of [["dim", "dim"], ["thumbnail-size", "size"], ["speed", "speed"]]) {
    $(id).addEventListener("input", (event) => { settings[property] = Number(event.target.value); syncSettings(); });
  }
  document.querySelectorAll(".swatch").forEach((button) => button.addEventListener("click", () => { settings.accent = button.dataset.color; syncSettings(); }));
  $("reset-settings").addEventListener("click", () => { Object.assign(settings, defaults); syncSettings(); });
  document.addEventListener("pointerdown", (event) => {
    if (!$("settings").hidden && !$("settings").contains(event.target) && !$("settings-button").contains(event.target)) setSettingsOpen(false);
  });
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape") {
      if (!$("settings").hidden) { setSettingsOpen(false); $("settings-button").focus(); }
      else if (!$("picker").hidden) closePicker();
      return;
    }
    if ($("picker").hidden || event.target instanceof HTMLInputElement || !$("settings").hidden) return;
    if (["ArrowRight", "ArrowLeft", "Home", "End"].includes(event.key)) {
      event.preventDefault();
      if (event.key === "Home") select(visible[0]);
      else if (event.key === "End") select(visible.at(-1));
      else move(event.key === "ArrowRight" ? 1 : -1);
      document.querySelector(".thumbnail.selected")?.focus({ preventScroll: true });
    } else if (event.key === "Enter" && (event.target === document.body || event.target.classList.contains("thumbnail"))) {
      event.preventDefault();
      apply();
    } else if (event.key.toLowerCase() === "f" && !event.ctrlKey && !event.metaKey) toggleFavorite();
  });
  new ResizeObserver(fitPreview).observe(document.querySelector(".stage"));
  new ResizeObserver(syncScroll).observe(thumbnailStrip);
  window.addEventListener("resize", () => {
    fitPreview();
    document.querySelector(".thumbnail.selected")?.scrollIntoView({ block: "nearest", inline: "nearest", behavior: "instant" });
    syncScroll();
  });
  document.querySelector(".desktop").style.backgroundImage = `url("${applied.src}")`;
  syncSettings();
  icons();
  renderGallery();
  openPicker();
})();
