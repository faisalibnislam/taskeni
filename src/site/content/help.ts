import "server-only";
import { HELP_CATEGORIES } from "./help/categories";
import { helpArticles } from "./load";

/** Every help category with its articles, in display order. */
export function helpTree() {
  return HELP_CATEGORIES.map((c) => ({ ...c, articles: helpArticles(c.slug) }));
}

const HELP_SUFFIX = " · Taskeni Help";

/**
 * The <title> of a help article: its `seoTitle` front matter (or its title) plus " · Taskeni Help".
 * Search results cut titles past about 60 characters and treat very short ones as thin, so a title
 * that comes out under 30 characters gets the category added; set `seoTitle` to control it.
 */
export function helpArticleTitle(a: { title: string; meta: Record<string, string> }, category: { title: string }) {
  const base = a.meta.seoTitle || a.title;
  const full = base + HELP_SUFFIX;
  return full.length >= 30 ? full : `${base}: ${category.title}${HELP_SUFFIX}`;
}

/** The <title> of a help category page. */
export function helpCategoryTitle(c: { title: string }) {
  return `${c.title}: guides and how-tos${HELP_SUFFIX}`;
}
