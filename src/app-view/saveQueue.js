/** Keep every chunk of an edit ahead of edits made while it is being saved. */
export function createSaveQueue() {
  let tail = Promise.resolve();
  return (save) => {
    const result = tail.then(save);
    // A rejected edit must not prevent later, independent edits from saving.
    tail = result.catch(() => {});
    return result;
  };
}
