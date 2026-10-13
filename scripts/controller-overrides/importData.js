/* Import copies the boards in a Taskeni JSON export into this workspace, with new ids.
   People, comments, history, and files stay behind. */
importData() {
  const input = document.createElement('input');
  input.type = 'file'; input.accept = '.json,application/json';
  input.onchange = () => {
    const file = input.files && input.files[0]; if (!file) return;
    const rd = new FileReader();
    rd.onload = () => {
      let s;
      try { s = JSON.parse(rd.result); } catch (e) { s = null; }
      const ok = s && s.boards && s.tasks && s.lists;
      if (!ok) { this.pushToast({ tone: 'error', title: "Couldn't import " + file.name, description: "It isn't a Taskeni export. Use a file made with Export JSON." }); return; }
      const boards = Object.values(s.boards).filter((b) => !b.archived);
      const nt = Object.values(s.tasks).filter((t) => !t.archived && boards.some((b) => b.id === t.boardId)).length;
      this.openDialog({
        kind: 'confirm', title: 'Import ' + boards.length + (boards.length === 1 ? ' board?' : ' boards?'),
        description: file.name + ' has ' + boards.length + (boards.length === 1 ? ' board' : ' boards') + ' and ' + nt + (nt === 1 ? ' task' : ' tasks') + '. They are added to this workspace as new boards. Comments, history, and files are not part of an export.',
        confirmLabel: 'Import boards',
        onConfirm: () => {
          const T = this.T; const S = this.S; const meId = S.session.userId;
          let made = 0;
          boards.forEach((src) => {
            const nid = T.uid('b'); const listMap = {}; const labelMap = {};
            const listIds = (src.listOrder || []).filter((lid) => s.lists[lid]).map((lid, i) => {
              const nl = T.uid('l'); listMap[lid] = nl;
              S.lists[nl] = { id: nl, boardId: nid, name: s.lists[lid].name, order: i, archived: false, wipLimit: s.lists[lid].wipLimit || null };
              return nl;
            });
            if (!listIds.length) return;
            const labels = (src.labels || []).map((l) => { const id = T.uid('lb'); labelMap[l.id] = id; return { id, name: l.name, tone: l.tone }; });
            S.boards[nid] = {
              id: nid, wsId: S.currentWorkspaceId, name: src.name, description: src.description || '', visibility: 'workspace',
              creatorId: meId, memberIds: [meId], starred: false, archived: false, icon: src.icon || 'columns-3', labels,
              completionListId: listMap[src.completionListId] || listIds[listIds.length - 1], listOrder: listIds,
              savedFilters: [], templates: [], fields: [], createdAt: Date.now(),
            };
            Object.values(s.tasks).filter((t) => t.boardId === src.id && !t.archived && listMap[t.listId]).forEach((t) => {
              this.addTask(nid, listMap[t.listId], t.title, true, {
                description: t.description || '', priority: t.priority || 'none',
                labelIds: (t.labelIds || []).map((x) => labelMap[x]).filter(Boolean),
                startDate: t.startDate || null, dueDate: t.dueDate || null, dueTime: t.dueTime || null, done: !!t.done, completedAt: t.done ? (t.completedAt || Date.now()) : null,
                checklists: (t.checklists || []).map((c) => ({ id: T.uid('cl'), title: c.title, items: (c.items || []).map((i) => ({ id: T.uid('ci'), text: i.text, done: !!i.done })) })),
                estimate: t.estimate || null,
              });
              made += 1;
            });
          });
          this.closeDialog();
          this.touch();
          this.go('/boards');
          this.pushToast({ tone: 'success', title: 'Import complete', description: boards.length + ' boards and ' + made + ' tasks added from ' + file.name + '.' });
        },
      });
    };
    rd.readAsText(file);
  };
  input.click();
}
