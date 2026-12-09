require 'rackup'
require_relative 'example'

ShowException = true
RouteDebug = false
egalite = Egalite::Handler.new

Rackup::Handler::WEBrick.run(egalite, Port: 5000)

