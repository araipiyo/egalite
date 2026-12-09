require 'test/unit'
require 'rexml/document'
require 'egalite'
require 'setup'

class OutercontextController < Egalite::Controller
  def get
    Rack::MockRequest.new(req.handler).get('/innercontext')
    url_for(action: 'view')
  end
end

class InnercontextController < Egalite::Controller
  def get
    'inner'
  end
end

class T_RenderingContext < Test::Unit::TestCase
  def test_url_generation_keeps_the_outer_request_route
    app = Egalite::Handler.new(routes: [Egalite::Route.new([[:controller]])])
    response = Rack::MockRequest.new(app).get('/outercontext')
    assert_equal '/outercontext/view', response.body
  end

  def test_fixed_route_fragment_round_trip
    route = Egalite::Route.new([[:param_fix, :edition, 'weekly'], [:action]])
    assert_equal [nil, 'index', [], {edition: 'weekly'}], route.match('/weekly/index')
    assert_equal '/weekly/index', route.url_for({})
  end

  def test_generated_links_and_forms_preserve_attribute_values
    url = "/O'Brien?a=1&b=2"
    controller = Object.new
    controller.define_singleton_method(:url_for) { |_options| url }
    [Egalite::HTMLTemplate, Egalite::CSRFTemplate].each do |engine|
      template = engine.new
      template.controller = controller
      html = template.handleTemplate(+"<div><a :action='index'>link</a><form :action='index' title=\"Reader's page\" method='get'></form></div>", {})
      document = REXML::Document.new(html)
      assert_equal url, document.elements['div/a'].attributes['href']
      assert_equal url, document.elements['div/form'].attributes['action']
      assert_equal "Reader's page", document.elements['div/form'].attributes['title']
    end
  end

  def test_input_and_parent_render_backslashes_literally
    value = 'book\\1'
    template = Egalite::HTMLTemplate.new
    %w[text hidden].each do |type|
      html = template.handleTemplate(+"<input type='#{type}' name='title'/>", {title: value})
      assert_equal value, REXML::Document.new(html).root.attributes['value']
    end
    html = template.handleTemplate(+"<parent name='layout'/>&=title;", {title: value}) { +'<p><yield/></p>' }
    assert_equal "<p>#{value}</p>", html
  end
end
