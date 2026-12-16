require 'test/unit'
require 'egalite'

class T_LinkTo < Test::Unit::TestCase
  def setup
    request = Rack::Request.new(Rack::MockRequest.env_for('/'))
    @controller = Egalite::Controller.new
    @controller.req = Egalite::Request.new(:rack_request => request)
    @controller.req.route = Egalite::Route.new([[:action]])
  end

  def test_escapes_title_with_route_params
    link = @controller.link_to('<script>x</script>', :action => :foo)
    assert_instance_of Egalite::NonEscapeString, link
    assert_equal "<a href='/foo'>&lt;script&gt;x&lt;/script&gt;</a>", link
  end

  def test_escapes_title_with_url_string
    link = @controller.link_to('<script>x</script>', 'http://example.com/')
    assert_instance_of Egalite::NonEscapeString, link
    assert_equal "<a href='http://example.com/'>&lt;script&gt;x&lt;/script&gt;</a>", link
  end

  def test_preserves_html_titles
    title = @controller.raw('<b>x</b>')
    assert_equal "<a href='/foo'><b>x</b></a>", @controller.link_to(title, :action => :foo)
    assert_equal "<a href='/foo'><b>x</b></a>", @controller.link_to(@controller.tags.b('x'), :action => :foo)
    assert_equal "<a href='http://example.com/'><b>x</b></a>", @controller.link_to(title, 'http://example.com/')
  end

  def test_converts_number_and_nil_to_text
    assert_equal "<a href='/foo'>123</a>", @controller.link_to(123, :action => :foo)
    assert_equal "<a href='/foo'></a>", @controller.link_to(nil, :action => :foo)
  end
end
