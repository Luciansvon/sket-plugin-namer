(function () {
  const STATES = ['solid', 'ghost', 'hidden'];
  const state = {
    items: [],
    filter: '',
    preset: 'all',
    loading: false,
    error: false
  };

  const els = {
    list: document.getElementById('entity-list'),
    empty: document.getElementById('state-empty'),
    loading: document.getElementById('state-loading'),
    error: document.getElementById('state-error'),
    hiddenCount: document.getElementById('hidden-count'),
    filterInput: document.getElementById('filter-input'),
    unhideBtn: document.getElementById('unhide-deep-btn')
  };

  function callRuby(action, payload) {
    if (window.sketchup && typeof window.sketchup[action] === 'function') {
      window.sketchup[action](payload);
    }
  }

  function render() {
    els.loading.hidden = !state.loading;
    els.error.hidden = !state.error;

    if (state.loading || state.error) {
      els.list.hidden = true;
      els.empty.hidden = true;
      return;
    }

    const query = state.filter.trim().toLowerCase();
    const filtered = state.items.filter((item) => {
      if (state.preset === 'unnamed' && !item.unnamed) return false;
      if (state.preset === 'ghost' && item.visState !== 'ghost') return false;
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

      const meta = document.createElement('div');
      meta.className = 'entity-meta';

      const title = document.createElement('span');
      title.className = 'entity-name';
      title.textContent = item.name;

      const dims = document.createElement('span');
      dims.className = 'entity-dims';
      dims.textContent = item.dims;

      meta.appendChild(title);
      meta.appendChild(dims);

      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'eye-btn';
      btn.dataset.state = item.visState;
      btn.textContent = item.visState;
      btn.setAttribute('aria-label', `Toggle visibility for ${item.name}, current state ${item.visState}`);
      btn.addEventListener('click', () => {
        const next = STATES[(STATES.indexOf(item.visState) + 1) % STATES.length];
        item.visState = next;
        callRuby('cycle_visibility', item.id);
        render();
      });

      li.appendChild(meta);
      li.appendChild(btn);
      els.list.appendChild(li);
    });
  }

  els.filterInput.addEventListener('input', (e) => {
    state.filter = e.target.value;
    render();
  });

  document.querySelectorAll('.chip').forEach((chip) => {
    chip.addEventListener('click', () => {
      document.querySelectorAll('.chip').forEach((c) => c.classList.remove('is-active'));
      chip.classList.add('is-active');
      state.preset = chip.dataset.preset;
      render();
    });
  });

  els.unhideBtn.addEventListener('click', () => {
    state.items.forEach((item) => {
      if (item.visState === 'hidden') item.visState = 'solid';
    });
    callRuby('unhide_all_deep', '');
    render();
  });

  window.PulginNamerUI = {
    setEntities(items) {
      state.loading = false;
      state.error = false;
      state.items = Array.isArray(items) ? items : [];
      render();
    },
    setLoading(flag) {
      state.loading = Boolean(flag);
      render();
    },
    setError(flag) {
      state.error = Boolean(flag);
      render();
    }
  };

  render();
})();
