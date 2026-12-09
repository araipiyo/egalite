require 'test/unit'
require 'rack/test'
require 'tmpdir'
require 'egalite'
require 'setup'

class EhtmlswitchController < Egalite::Controller
  def modern
    self.template_file = 'modern.ehtml'
    {title: 'new'}
  end

  def legacy
    self.template_file = 'old.html'
    {}
  end

  def filter_on_html_load(html, _file)
    html.sub('TRANSLATED', 'translated')
  end

  def after_filter_html(html)
    html + '!'
  end
end

class T_EHTML < Test::Unit::TestCase
  def render(source, values = {})
    Egalite::EHTMLTemplate.new('page.ehtml').render(source, values)
  end

  def test_text_attributes_and_trusted_body_fragments
    text = 'A & "B"'
    markup = Egalite::HTMLTagBuilder.b(text)
    html = render('<p title="{{ text }}">{{ text }} {{ label }}</p>', text: text, label: markup)
    assert_equal '<p title="A &amp; &quot;B&quot;">A &amp; &quot;B&quot; <b>A &amp; &quot;B&quot;</b></p>', html
    assert_raise(Egalite::EHTMLTemplate::Error) { render('<p title="{{ v }}" />', v: markup) }
    assert_raise(Egalite::EHTMLTemplate::Error) { render('<title>{{ v }}</title>', v: markup) }
    assert_equal "<!doctype html>\n<html><body>text</body></html>", render('<html><body>text</body></html>')
    assert_equal '<p>{{ name }}</p>', render('<p>{{ name }}</p>', name: '{{ name }}')
  end

  def test_both_spellings_in_body_and_attributes
    values = {name: 'A & B', user: {'name' => 'nested'}, 'user.name' => 'flat'}
    source = '<p title="&=name;">&=name; / {{ name }} / &=.user.name; / {{ user.name }} / &=user.name;</p>'
    assert_equal '<p title="A &amp; B">A &amp; B / A &amp; B / nested / nested / flat</p>', render(source, values)
    assert_equal '<p>1</p>', render('<p>&=section/1;</p>', 'section/1' => 1)
    assert_equal '<p title=""></p>', render('<p title="&=missing;">&=missing;</p>')
    assert_raise(Egalite::EHTMLTemplate::Error) { render('<p>{{ missing }}</p>') }
    assert_equal '<p>&amp;=name;</p>', render('<p>&amp;=name;</p>', values)
    assert_equal '<p>&amp;=name; {{ name }}</p>', render('<p>&=label;</p>', label: '&=name; {{ name }}')
  end

  def test_legacy_spelling_obeys_ehtml_context_rules
    source = '<group name="rows"><a href="&=path;">&=label;</a></group>'
    markup = Egalite::HTMLTagBuilder.b('A & B')
    assert_equal '<a href="/list?a=1&amp;b=2"><b>A &amp; B</b></a>',
                 render(source, rows: [{path: '/list?a=1&b=2', label: markup}])
    assert_raise(Egalite::EHTMLTemplate::Error) { render('<p title="&=label;" />', label: markup) }
    assert_raise(Egalite::EHTMLTemplate::Error) { render('<a href="&=path;" />', path: '//other.example/') }
    assert_raise(Egalite::EHTMLTemplate::Error) { render('<input name="&=name;" />', name: 'item') }
  end

  def test_default_html_engine_keeps_its_original_syntax
    source = +'<p>&=name; / &=.user.name; / {{ name }}</p>'
    assert_equal '<p>A &amp; B / nested / {{ name }}</p>',
                 Egalite::HTMLTemplate.new.handleTemplate(source, {name: 'A & B', user: {name: 'nested'}})
  end

  def test_nested_scopes_and_conditions
    source = '<ul><group name="rows"><if name="shown"><li>{{ page.title }}: {{ name }}</li></if>' \
             '<unless name="shown"><li>hidden</li></unless></group></ul>'
    values = {page: {'title' => 'T'}, name: 'parent', shown: true,
              rows: [{'name' => 'first', shown: false}, {name: 'second', shown: true}]}
    assert_equal '<ul><li>hidden</li><li>T: second</li></ul>', render(source, values)
    assert_equal '<ul></ul>', render(source, values.merge(rows: []))
  end

  def test_local_urls_and_template_errors
    source = '<a href="{{ path }}">link</a>'
    assert_equal '<a href="/list?a=1&amp;b=2">link</a>', render(source, path: '/list?a=1&b=2')
    ['https://other.example/', '//other.example/', 'list'].each do |url|
      assert_raise(Egalite::EHTMLTemplate::Error) { render(source, path: url) }
    end
    error = assert_raise(Egalite::EHTMLTemplate::Error) { render('<main><p>{{ title }}</p></main>') }
    assert_include error.message, 'page.ehtml (/main/p)'
    assert_include error.message, 'title'
    syntax_error = assert_raise(Egalite::EHTMLTemplate::Error) { render("<main>\n<p></main>") }
    assert_include syntax_error.message, 'page.ehtml:2:'
    ['<p>{{ title</p>', '<include />', '<div style="{{ color }}" />'].each do |invalid|
      assert_raise(Egalite::EHTMLTemplate::Error) { render(invalid) }
    end
  end

  def test_demo_form_and_csrf_across_real_requests
    demo = Rack::Builder.parse_file(File.expand_path('../examples/ehtml/config.ru', __dir__))
    client = Rack::Test::Session.new(demo)
    page = client.get('/ehtmlpreview')
    assert_equal 200, page.status
    assert_include page.body, '<li><a href="/ehtmlpreview">最初に戻る</a></li>'
    token = page.body[/name="csrf" value="([^"]+)"/, 1]
    assert_not_nil token
    assert_equal 'private, no-store', page['cache-control']
    assert_equal 403, client.post('/ehtmlpreview', name: 'A & B').status
    result = client.post('/ehtmlpreview', name: 'A & B', csrf: token)
    assert_equal 200, result.status
    assert_include result.body, 'こんにちは、A &amp; Bさん'
    assert_include result.body, 'value="A &amp; B"'
  end
  def test_switch_preserves_filters_and_custom_mutating_engine
    custom = Class.new do
      attr_writer :controller
      def handleTemplate(html, _values)
        html.replace('custom')
        nil
      end
    end
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, 'modern.ehtml'), '<p>TRANSLATED {{ title }}</p>')
      File.write(File.join(dir, 'old.html'), 'old')
      request = Rack::MockRequest.new(Egalite::Handler.new(template_path: dir, template_engine: custom))
      assert_equal '<p>translated new</p>!', request.get('/ehtmlswitch/modern').body
      assert_equal 'custom!', request.get('/ehtmlswitch/legacy').body
    end
  end
end
