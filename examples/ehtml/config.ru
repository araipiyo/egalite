require 'egalite'
require 'sequel'

class EhtmlpreviewController < Egalite::CSRFController
  protect_from_csrf

  def get
    session.create unless session.sstr
    page('Egalite')
  end

  def post
    page(params[:name].to_s)
  end

  private

  def page(name)
    self.template_file = 'preview.ehtml'
    {name: name, links: [{label: '最初に戻る', path: '/ehtmlpreview'}]}
  end
end

db = Sequel.sqlite
Egalite::SessionSequel.create_table(db)
run Egalite::Handler.new(db: db, session_handler: Egalite::SessionSequel,
                         template_path: File.join(__dir__, 'pages'))
