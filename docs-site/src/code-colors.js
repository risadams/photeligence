// The Ris Ink code palette: code sits on dark parchment in both themes.
const colors = {
  text: '#f0e6d2',
  comment: '#a49a8e',
  keyword: '#e8659a',
  fn: '#b183b5',
  string: '#5ba3b8',
  number: '#c48a1e',
  type: '#b8875f',
  punctuation: '#c8b89a',
};

const theme = (backgroundColor) => ({
  plain: { color: colors.text, backgroundColor },
  styles: [
    { types: ['comment', 'shebang'], style: { color: colors.comment, fontStyle: 'italic' } },
    { types: ['keyword', 'builtin', 'parameter'], style: { color: colors.keyword } },
    { types: ['function', 'operator', 'url'], style: { color: colors.fn } },
    { types: ['string'], style: { color: colors.string } },
    { types: ['number', 'boolean', 'constant'], style: { color: colors.number } },
    { types: ['class-name', 'variable'], style: { color: colors.type } },
    { types: ['punctuation'], style: { color: colors.punctuation } },
  ],
});

export const themes = { light: theme('#2a2220'), dark: theme('#1a1210') };
