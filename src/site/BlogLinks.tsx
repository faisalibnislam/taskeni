import { blogPosts, formatDate, readingMinutes, type Doc } from "./content/load";
import { Section } from "./ui";
import "./docs/docs.css";

/**
 * "From the blog" on a feature, team or compare page: the posts that name that page in their front
 * matter (`pages: /features/mcp, /compare/trello`). Each post already links out to these pages, so this
 * links back and keeps every post reachable from the pages it's about. Renders nothing when no post
 * names the page.
 */
export function postsAbout(path: string, posts: Doc[] = blogPosts()): Doc[] {
  return posts.filter((p) => (p.meta.pages || "").split(",").map((s) => s.trim()).includes(path));
}

export function BlogLinks({ path }: { path: string }) {
  const posts = postsAbout(path);
  if (!posts.length) return null;
  return (
    <Section labelledBy="blog-h">
      <h2 id="blog-h" className="site-h2">From the blog</h2>
      <ul className="docs-posts" style={{ marginTop: 20 }}>
        {posts.map((p) => (
          <li key={p.slug}>
            <a href={`/blog/${p.slug}`} className="docs-post">
              <time className="docs-post-date" dateTime={p.meta.date}>{formatDate(p.meta.date)}</time>
              <span>
                <h3 className="docs-post-title">{p.title}</h3>
                <span className="docs-post-desc">{p.description}</span>
                <span className="docs-post-meta">{readingMinutes(p.body)} min read</span>
              </span>
            </a>
          </li>
        ))}
      </ul>
    </Section>
  );
}
