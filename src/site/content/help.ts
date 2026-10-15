import "server-only";
import { HELP_CATEGORIES } from "./help/categories";
import { helpArticles } from "./load";

/** Every help category with its articles, in display order. */
export function helpTree() {
  return HELP_CATEGORIES.map((c) => ({ ...c, articles: helpArticles(c.slug) }));
}
