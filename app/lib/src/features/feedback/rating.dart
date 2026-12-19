enum Rating {
  helpful('有帮助'),
  irrelevant('这次不相关 · 暂停一小时'),
  stop('不再提醒 · 停止这条跟进');

  const Rating(this.label);
  final String label;
}
