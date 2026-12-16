$LOAD_PATH << File.join(File.dirname(__FILE__), '../lib/')

require 'rubygems'
require 'test/unit'
require 'egalite'
require 'egalite/m17n'

require 'rack/test'

require 'setup'

class FrenchController < Egalite::Controller
  include Egalite::M17N::Filters

  def get
    {:g => [:text => 'Do you speak English?']}
  end
  def langcode
    @lang.langcode
  end
  def dlg
    delegate(:action => :msg, :message => 'I am an English man.')
  end
  def msg
    {:message => params[:message]}
  end
  def placeholder
    _("Hoge {0}.", "foo")
  end
end

class T_Translation < Test::Unit::TestCase
  include Rack::Test::Methods

  def setup
    Egalite::M17N::Translation.load(File.join(File.dirname(__FILE__),'m17n.txt'))
    Egalite::M17N::Translation.allow_content_negotiation = true
    Egalite::M17N::Translation.user_default_lang = 'en'
  end
  def app
    Egalite::Handler.new(:template_path => File.dirname(__FILE__))
  end

  def render_message(message)
    Egalite::HTMLTemplate.new.handleTemplate(+'&=message;', :message => message)
  end

  def test_html_placeholders_without_a_language
    controller = FrenchController.new
    message = controller.tags.b('{0} {1} {2}')
    result = controller._(message, ['<x> & y', controller.raw('<i>ok</i>'), controller.tags.b('a & b')])

    assert_instance_of Egalite::NonEscapeString, result
    assert_equal '<b>&lt;x&gt; &amp; y <i>ok</i> <b>a &amp; b</b></b>', result
    assert_equal result, render_message(result)
    assert_equal '<b>{0} {1} {2}</b>', message
  end

  def test_untranslated_html_escapes_newline_separated_values
    controller = FrenchController.new
    french = Egalite::M17N::Translation.lang('fr')
    message = controller.raw('<b>{1} {0} {1}</b>')
    result = french.translate_string(controller, :placeholder, message, "A & B\n<x>")

    assert_instance_of Egalite::NonEscapeString, result
    assert_equal '<b>&lt;x&gt; A &amp; B &lt;x&gt;</b>', result
  end

  def test_html_preserves_a_single_tag_placeholder
    controller = FrenchController.new
    english = Egalite::M17N::Translation.lang('en')
    message = controller.raw('Hoge {0}.')
    tag = controller.tags.b('x\&y')
    result = english.translate_string(controller, :placeholder, message, tag)
    assert_equal 'Hoge <b>x\&amp;y</b>.', result
  end

  def test_dictionary_match_uses_the_translated_string_type
    controller = FrenchController.new
    french = Egalite::M17N::Translation.lang('fr')
    result = french.translate_string(controller, :placeholder, controller.raw('Hoge {0}.'), ['A & B'])

    assert_instance_of String, result
    assert_equal 'A & B Piyo.', result
    assert_equal 'A &amp; B Piyo.', render_message(result)
  end

  def test_plain_message_leaves_escaping_to_the_template
    result = FrenchController.new._('Hello {0}', ['A & B'])
    assert_instance_of String, result
    assert_equal 'Hello A & B', result
    assert_equal 'Hello A &amp; B', render_message(result)
  end

  def test_string_translation
    # English
    get "/french/placeholder"
    assert last_response.ok?
    assert_no_match /foo Piyo./, last_response.body
    assert_match  /Hoge foo./, last_response.body
    
    # French
    get "/french/placeholder", {}, {'HTTP_ACCEPT_LANGUAGE' => 'ja,fr;q=0.8,en'}
    assert last_response.ok?
    assert_match /foo Piyo./, last_response.body
    assert_no_match  /Hoge foo./, last_response.body
  end
  def test_translation
    # English
    get "/french"
    assert last_response.ok?
    assert_no_match /Parlez vous Francais\?/, last_response.body
    assert_match  /Do you speak English\?/, last_response.body
    assert_no_match /Prix/, last_response.body
    assert_match  /Price/, last_response.body
    assert_no_match /Nom de Produit/, last_response.body
    assert_match  /Product Name/, last_response.body
    assert_no_match %r|/hoge/itembtn1_fr.jpg|, last_response.body
    assert_match %r|/hoge/itembtn1.jpg|, last_response.body

    # French
    get "/french", {}, {'HTTP_ACCEPT_LANGUAGE' => 'ja,fr;q=0.8,en'}
    assert last_response.ok?
    assert_match /Parlez vous Francais\?/, last_response.body
    assert_no_match  /Do you speak English\?/, last_response.body
    assert_match /Prix/, last_response.body
    assert_no_match  /Price/, last_response.body
    assert_match /Nom de Produit/, last_response.body
    assert_no_match  /Product Name/, last_response.body
    assert_match %r|/hoge/itembtn1_fr.jpg|, last_response.body
    assert_no_match %r|/hoge/itembtn1.jpg|, last_response.body
  end
  def test_translationmsg
    # English
    get "/french/dlg"
    assert last_response.ok?
    assert_no_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_match  /I am an English man\./, last_response.body
    
    get "/french/dlg", {}, {'HTTP_ACCEPT_LANGUAGE' => 'en,fr;q=0.8'}
    assert last_response.ok?
    assert_no_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_match  /I am an English man\./, last_response.body
    get "/french/dlg", {}, {'HTTP_ACCEPT_LANGUAGE' => 'fr', 'HTTP_HOST' => 'en.example.com'}
    
    assert last_response.ok?
    assert_no_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_match  /I am an English man\./, last_response.body
    
    # French
    get "/french/dlg", {}, {'HTTP_ACCEPT_LANGUAGE' => 'ja,fr;q=0.8,en'}
    assert_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_no_match  /I am an English man\./, last_response.body

    get "/french/dlg", {}, {'HTTP_HOST' => 'fr.example.com'}
    assert_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_no_match  /I am an English man\./, last_response.body

    get "/french/dlg", {}, {'HTTP_ACCEPT_LANGUAGE' => 'zh-hans-cn'}
    assert_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_no_match  /I am an English man\./, last_response.body

    get "/french/dlg", {}, {'HTTP_ACCEPT_LANGUAGE' => 'fr-fr'}
    assert_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_no_match  /I am an English man\./, last_response.body

    get "/french/dlg", {}, {'HTTP_ACCEPT_LANGUAGE' => 'fr_fr'}
    assert_match  /@@@Je suis un Francais\.@@@/, last_response.body
    assert_no_match  /I am an English man\./, last_response.body
  end
  def test_langcode
    get "/french/langcode"
    assert last_response.ok?
    assert_equal "en", last_response.body

    get "/french/langcode", {}, {'HTTP_HOST' => 'fr.example.com'}
    assert last_response.ok?
    assert_equal "fr", last_response.body

    get "/french/langcode", {}, {'HTTP_HOST' => 'zh-hans-cn.example.com'}
    assert last_response.ok?
    assert_equal "fr", last_response.body
  end
end

