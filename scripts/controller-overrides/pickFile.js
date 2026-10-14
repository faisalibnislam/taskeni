/* Opens a file picker and resolves with the chosen File (or null). */
pickFile(accept) {
  return new Promise((resolve) => {
    const input = document.createElement('input');
    input.type = 'file'; input.accept = accept;
    input.onchange = () => resolve((input.files && input.files[0]) || null);
    input.click();
  });
}
