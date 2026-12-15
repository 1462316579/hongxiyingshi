/// 分类/列表页通用筛选选项（避免多处硬编码不一致）。
const List<(String, String)> kVodSortOptions = <(String, String)>[
  ('new', '最新'),
  ('hot', '最热'),
  ('score', '高分'),
  ('comments', '评论最多'),
];

const Map<String, String> kVodSortOptionMap = <String, String>{
  'new': '最新',
  'hot': '最热',
  'score': '高分',
  'comments': '评论最多',
};
