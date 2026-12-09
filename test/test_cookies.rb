require 'test/unit'
require 'egalite'
require 'rack/test'
require 'setup'

class CookiecheckController < Egalite::Controller
  def issue
    cookies['pref+mode'] = {value: 'dark', path: '/cookiecheck'}
    'issued'
  end

  def get
    cookies.keys.sort.join(',')
  end

  def refresh
    cookies['theme'] = cookies.fetch('theme')
    'refreshed'
  end

  def update_preferences
    req.rack_request.cookies.merge!('counter' => cookies.fetch('counter'))
    cookies.fetch('theme') << '-updated'
    'updated'
  end
end

class T_Cookies < Test::Unit::TestCase
  include Rack::Test::Methods

  def app
    Egalite::Handler.new
  end

  def test_reading_a_cookie_does_not_multiply_encoded_names
    get '/cookiecheck/issue'
    assert_match(/\Apref%2Bmode=dark; path=\/cookiecheck/, last_response.headers['set-cookie'])

    3.times do
      get '/cookiecheck'
      assert_equal 'pref%2Bmode', last_response.body
      assert_nil last_response.headers['set-cookie']
    end
  end

  def test_explicit_assignment_refreshes_an_existing_cookie
    set_cookie 'theme=dark; path=/'
    set_cookie 'other=untouched; path=/cookiecheck'
    get '/cookiecheck/refresh'

    headers = Array(last_response.headers['set-cookie'])
    assert_equal 1, headers.length
    assert_match(/\Atheme=dark; path=\/; expires=/, headers.first)
  end

  def test_bulk_assignment_and_in_place_edits_are_written
    set_cookie 'counter=1; path=/'
    set_cookie 'theme=dark; path=/'
    set_cookie 'other=untouched; path=/'
    get '/cookiecheck/update_preferences'

    headers = Array(last_response.headers['set-cookie'])
    assert_equal ['counter=1', 'theme=dark-updated'], headers.map { |header| header.split(';', 2).first }.sort
  end
end
