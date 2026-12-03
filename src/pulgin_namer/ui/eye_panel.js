(function () {
  const state = {
    items: [],
    filter: '',
    preset: 'all',
    loading: false,
    error: false,
    focusedPath: null
  };

  const els = {
    list: document.getElementById('entity-list'),
    empty: document.getElementById('state-empty'),
    loading: document.getElementById('state-loading'),
    error: document.getElementById('state-error'),
    hiddenCount: document.getElementById('hidden-count'),
    filterInput: document.getElementById('filter-input'),
    unhideBtn: document.getElementById('unhide-deep-btn'),
    refreshBtn: document.getElementById('refresh-btn')
  };
  const focusMessage = document.getElementById('focus-message');

  function callRuby(action, payload) {
    if (window.sketchup && typeof window.sketchup[action] === 'function') {
      state.loading = true;
      state.error = false;
      render();
      window.sketchup[action](payload);
    }
  }

  function render() {
    els.loading.hidden = !state.loading;
    els.error.hidden = !state.error;
    els.refreshBtn.disabled = state.loading;
    els.unhideBtn.disabled = state.loading || state.error || !state.items.some((item) => item.visState === 'hidden');

    if (state.loading || state.error) {
      els.list.hidden = true;
      els.empty.hidden = true;
      return;
    }

    const query = state.filter.trim().toLowerCase();
    const filtered = state.items.filter((item) => {
      if (state.preset === 'unnamed' && !item.unnamed) return false;
      if (state.preset === 'hidden' && item.visState !== 'hidden') return false;
      if (!query) return true;
      return item.name.toLowerCase().includes(query) || item.dims.toLowerCase().includes(query);
    });

    const hiddenTotal = state.items.filter((i) => i.visState === 'hidden').length;
    els.hiddenCount.textContent = String(hiddenTotal);

    if (filtered.length === 0) {
      els.list.hidden = true;
      els.empty.hidden = false;
      return;
    }

    els.empty.hidden = true;
    els.list.hidden = false;
    els.list.innerHTML = '';

    filtered.forEach((item) => {
      const li = document.createElement('li');
      li.className = 'entity-item';

      const meta = document.createElement('button');
      meta.type = 'button';
      meta.className = 'entity-meta';
      meta.dataset.path = item.path;
      const targetName = item.context ? `${item.context} / ${item.name}` : item.name;
      meta.title = targetName;
      meta.setAttribute('aria-label', `Focus on ${targetName}`);
      meta.setAttribute('aria-current', String(item.path === state.focusedPath));
      meta.addEventListener('click', () => window.sketchup.focus_entity(item.path));

      const title = document.createElement('span');
      title.className = 'entity-name';
      title.textContent = item.name;

      const dims = document.createElement('span');
      dims.className = 'entity-dims';
      dims.textContent = item.dims;

      meta.appendChild(title);
      meta.appendChild(dims);
      if (item.context) {
        const context = document.createElement('span');
        context.className = 'entity-context';
        context.textContent = item.context;
        meta.appendChild(context);
      }

      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'eye-btn';
      btn.dataset.state = item.visState;
      const visible = item.visState !== 'hidden';
      btn.textContent = visible ? 'Visible' : 'Hidden';
      btn.setAttribute('aria-label', `Visibility for ${item.name}`);
      btn.setAttribute('aria-pressed', String(visible));
      btn.addEventListener('click', () => callRuby('toggle_visibility', item.id));

      li.appendChild(meta);
      li.appendChild(btn);
      els.list.appendChild(li);
    });
  }

  els.filterInput.addEventListener('input', (e) => {
    state.filter = e.target.value;
    render();
  });

  const presets = document.querySelectorAll('[data-preset]');
  presets.forEach((chip) => {
    chip.addEventListener('click', () => {
      presets.forEach((preset) => {
        const selected = preset === chip;
        preset.classList.toggle('is-active', selected);
        preset.setAttribute('aria-pressed', String(selected));
      });
      state.preset = chip.dataset.preset;
      render();
    });
  });

  els.refreshBtn.addEventListener('click', () => callRuby('refresh_entities', ''));
  els.unhideBtn.addEventListener('click', () => callRuby('unhide_all_deep', ''));

  window.PulginNamerUI = {
    setEntities(items) {
      state.loading = false;
      state.error = false;
      state.items = Array.isArray(items) ? items : [];
      if (!state.items.some((item) => item.path === state.focusedPath)) state.focusedPath = null;
      focusMessage.hidden = true;
      render();
    },
    setFocus(path, message) {
      state.focusedPath = path;
      els.list.querySelectorAll('[data-path]').forEach((button) => {
        button.setAttribute('aria-current', String(button.dataset.path === path));
      });
      focusMessage.textContent = message;
      focusMessage.hidden = !message;
    },
    setLoading(flag) {
      state.loading = Boolean(flag);
      render();
    },
    setError(flag) {
      state.error = Boolean(flag);
      if (state.error) state.loading = false;
      render();
    }
  };

  render();
  callRuby('refresh_entities', '');
})();
