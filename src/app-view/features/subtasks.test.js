import { describe, expect, test } from 'vitest';
import { parentOf, isSubtask, parentLabel, keyOrParent, subProgress } from './subtasks';

function state() {
  const t = (id, extra = {}) => ({ id, key: 'TSK-' + id.slice(1), title: 'Task ' + id, ...extra });
  return {
    tasks: {
      t1: t('t1', { title: 'Social Media Creation' }),
      t2: t('t2', { title: 'G2', parentId: 't1' }),
      t3: t('t3', { parentId: 'gone' }),
      t4: t('t4', { parentId: 't5' }),
      t5: t('t5', { title: '' }),
    },
  };
}

describe('subtasks', () => {
  test('a task with a parent that exists is a subtask', () => {
    const S = state();
    expect(parentOf(S, S.tasks.t2)).toBe(S.tasks.t1);
    expect(isSubtask(S, S.tasks.t2)).toBe(true);
    expect(isSubtask(S, S.tasks.t1)).toBe(false);
  });

  test('a subtask whose parent is gone counts as top-level again', () => {
    const S = state();
    expect(parentOf(S, S.tasks.t3)).toBe(null);
    expect(isSubtask(S, S.tasks.t3)).toBe(false);
    expect(keyOrParent(S, S.tasks.t3)).toBe('TSK-3');
  });

  test('subtasks name their parent instead of their key', () => {
    const S = state();
    expect(parentLabel(S, S.tasks.t2)).toBe('in Social Media Creation');
    expect(keyOrParent(S, S.tasks.t2)).toBe('in Social Media Creation');
    expect(keyOrParent(S, S.tasks.t1)).toBe('TSK-1');
    expect(parentLabel(S, S.tasks.t1)).toBe('');
    expect(parentLabel(S, S.tasks.t4)).toBe('in Untitled task');
  });

  test('progress counts done subtasks', () => {
    expect(subProgress([])).toEqual({ done: 0, total: 0, label: '' });
    expect(subProgress([{ done: true }, { done: false }, { done: true }])).toEqual({ done: 2, total: 3, label: '2 of 3 done' });
  });
});
