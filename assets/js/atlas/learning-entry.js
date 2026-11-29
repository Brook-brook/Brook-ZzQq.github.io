// A public entry selector. Choice stays in this document; it is not a learning record.
const root = document.querySelector('[data-learning-entry]');
if (root) {
  const select = root.querySelector('select');
  const panels = [...root.querySelectorAll('[data-entry-panel]')];
  if (select && panels.length === select.options.length && panels.every(panel =>
    [...select.options].some(option => option.value === panel.dataset.entryPanel))) {
    const render = () => {
      for (const panel of panels) panel.hidden = panel.dataset.entryPanel !== select.value;
      root.querySelector('[data-entry-status]').textContent = `已显示：${select.selectedOptions[0].textContent}。选择只保留在本页，不记录完成。`;
    };
    select.addEventListener('change', render);
    render();
    root.querySelector('[data-entry-control]').hidden = false;
  }
}
