module ApplicationHelper
  def render_markdown(text)
    renderer = Redcarpet::Render::HTML.new(
      filter_html: true,
      hard_wrap: true
    )

    markdown = Redcarpet::Markdown.new(
      renderer,
      tables: true,
      fenced_code_blocks: true,
      autolink: true,
      strikethrough: true
    )

    markdown.render(text).html_safe
  end
end
