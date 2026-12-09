require 'rackup'
require_relative 'example'

ShowException = ENV['EGALITE_SHOW_EXCEPTION'] == '1'
RouteDebug = false
egalite = Egalite::Handler.new

Rackup::Handler::WEBrick.run(egalite, Port: 5000)

