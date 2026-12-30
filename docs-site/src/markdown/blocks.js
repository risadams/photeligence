// Turns what a page can write in plain Markdown, which GitHub shows too, into the site's own
// blocks. docs-site/README.md shows how each one is written.
const box = (tag, className, children) => ({
  type: tag,
  data: { hName: tag, hProperties: { className: className ? className.split(' ') : [] } },
  children,
});

// Pictures, then a line in italics right under them. They lie on a pale wash.
function shot(nodes, at) {
  const line = nodes[at];
  if (line.type !== 'paragraph') {
    return null;
  }
  const parts = line.children.filter((node) => node.type !== 'text' || node.value.trim() !== '');
  const caption = parts.at(-1);
  const images = parts.slice(0, -1);
  if (caption?.type !== 'emphasis' || images.length === 0 || images.some((node) => node.type !== 'image')) {
    return null;
  }
  const isWide = images.some((image) => /(ipad|not-sure|rule)\.webp$/.test(image.url));
  const wash = box('div', 'shot__wash dab', []);
  const made = box('figure', isWide ? 'shot shot--wide' : 'shot', [wash, ...images, box('figcaption', 'hand', caption.children)]);
  return { taken: 1, made: [made] };
}

// GitHub's alerts, which start with a title in bold.
function note(nodes, at) {
  const quote = nodes[at];
  const first = quote.type === 'blockquote' ? quote.children[0] : null;
  const title = first?.children?.[1];
  if (!/^\[!NOTE\]\n?$/.test(first?.children?.[0]?.value ?? '') || title?.type !== 'strong') {
    return null;
  }
  // Without an empty line under the title, the words after it are in the same paragraph.
  const rest = first.children.slice(2);
  if (rest[0]?.type === 'text') {
    rest[0] = { ...rest[0], value: rest[0].value.trimStart() };
  }
  const body = [...(rest.length > 0 ? [{ type: 'paragraph', children: rest }] : []), ...quote.children.slice(1)];
  return { taken: 1, made: [box('aside', 'note', [box('p', 'note__title', title.children), ...body])] };
}

// `[date]` is something that still has to be filled in before the site can go out.
export const isBlank = (text) => /^\[.+\]$/.test(text);
function blanks(node) {
  if (node.type === 'inlineCode' && isBlank(node.value)) {
    node.data = { hName: 'mark', hProperties: { className: ['blank'] } };
  }
  node.children?.forEach(blanks);
}

export default function blocks() {
  return (tree) => {
    const nodes = tree.children;
    const made = [];
    for (let at = 0; at < nodes.length; ) {
      const block = shot(nodes, at) ?? note(nodes, at);
      made.push(...(block?.made ?? [nodes[at]]));
      at += block?.taken ?? 1;
    }
    tree.children = made;
    blanks(tree);
  };
}
