$LOAD_PATH << File.dirname(__FILE__)

require "egalite/version"

require 'rack'
require 'egalite/blank'

require 'egalite/stringify_hash'

require 'egalite/template'
require 'egalite/route'
require 'egalite/session'
require 'egalite/helper'

require 'time'
require 'monitor'
require 'digest/md5'

class CriticalError < RuntimeError
end

module Egalite
  autoload :EHTMLTemplate, 'egalite/ehtml_template'
  class UserError < RuntimeError
    # ユーザーの手順によるエラーを記録する。ログに残らない。
  end
  class SystemError < RuntimeError
    # システムのエラーを記録する。ログに残る。
  end

  module AccessLogger
    LogFile = Struct.new(:directory, :date, :io)
    private_constant :LogFile
    @files = []
    @lock = Monitor.new

    class << self
      def io=(io)
        @lock.synchronize { @io = io }
      end

      def open(dir)
        log = @lock.synchronize do
          file = open_log(dir, Date.today)
          @files << file
          file
        end
        begin
          yield
        ensure
          @lock.synchronize do
            @files.delete(log)
            log.io.close
          end
        end
      end

      def write(line)
        @lock.synchronize do
          log = @files.last
          return @io&.puts(line) unless log

          today = Date.today
          if log.date != today
            replacement = open_log(log.directory, today)
            log.io.close
            log.io = replacement.io
            log.date = today
          end
          log.io.puts(line)
        end
      end

      private

      def open_log(directory, date)
        filename = "egaliteaccess-#{date.iso8601}-p#{Process.pid}.log"
        LogFile.new(directory, date, File.open(File.join(directory, filename), "a"))
      end
    end
  end
  
  class DebugLogger
    def initialize(path)
      @path = path
    end
    def puts(s)
      open(@path, "a") { |f|
        begin
          f.flock(File::LOCK_EX)
          f.puts s
          f.flush
        ensure
          f.flock(File::LOCK_UN)
        end
      }
    end
  end
  
  module ErrorLogger
   @@table = nil
   @@admin_emails = nil
   @@email_from = nil
   @@do_not_catch = false
   class <<self
    def create_table(db, opts = {})
      table = opts[:table_name] || :logs
      
      db.create_table(table) {
        primary_key :id, :integer, :auto_increment => true
        column :severity, :varchar
        column :ipaddress, :varchar
        column :text, :varchar
        column :url, :varchar
        column :md5, :varchar
        column :created_at, :timestamp
        column :checked_at, :timestamp
      }
    end
    def table=(t)
      @@table=t
    end
    def admin_emails=(t)
      @@admin_emails=t
    end
    def email_from=(t)
      @@email_from=t
    end
    def do_not_catch=(t)
      @@do_not_catch=t
    end
    def write(hash, sendmail = false)
      hash[:md5] = Digest::MD5.hexdigest(hash[:text]) unless hash[:md5]
      if (hash[:severity] == 'critical' or sendmail) and @@admin_emails
        Sendmail.send(hash[:text],{
          :from => @@email_from || "egalite@example.com",
          :to => @@admin_emails,
          :subject => "Exception report from Egalite framework."
        })
      end
      if @@table
        @@table.insert(hash) rescue nil
      end
    end
    def write_exception(e, hash, sendmail = false)
      severity = 'exception'
      severity = 'security' if e.is_a?(SecurityError)
      severity = 'critical' if e.is_a?(CriticalError)
      
      text = "#{e.to_s}\n#{e.backtrace.join("\n")}"
      
      ErrorLogger.write({:severity => severity, :text => text}.merge(hash),sendmail)
    end
    def catch_exception(sendmail = false, hash = {})
      begin
        yield
      rescue StandardError, SecurityError => e
        ErrorLogger.write_exception(e, hash, sendmail)
        if @@do_not_catch
          raise e
        end
      end
    end
   end
  end

class Controller
  attr_accessor :env, :req, :params, :template_file, :log_values
  undef id if defined? id

  # filters
  def before_filter
    true
  end
  def after_filter_return_value(response) # right after controller
    response
  end
  def after_filter_html(response) # html after template filter
    response
  end
  def after_filter(response) # after filter for final http output
    response
  end
  def filter_on_html_load(html, htmlfile)
    html
  end
  
  # accessors
  def db
    @env.db
  end
  def cookies
    @req.cookies
  end
  def session
    @req.session
  end
  def id
    @params[:id]
  end
  
  # results
  def notfound
    EgaliteResponse.new(:notfound)
  end
  def redirect(url)
    url = url_for(url) if url.is_a?(Hash)
    EgaliteResponse.new(:redirect, url)
  end
  alias :redirect_to :redirect
  
  def redirect_permanent(url)
    url = url_for(url) if url.is_a?(Hash)
    [301,{'Location' => url}, [url]]
  end
  
  def delegate(params)
    EgaliteResponse.new(:delegate, params)
  end
  def include(params)
    raw(req.handler.inner_dispatch(req, params)[2].join)
  end
  def send_file(path, content_type = nil)
    ext = File.extname(path)[1..-1]

    if File.file?(path) && File.readable?(path)
      s = File.binread(path)
      return [200, {
         "Last-Modified"  => File.mtime(path).rfc822,
         "Content-Type"   => content_type || MIME_TYPES[ext] || "text/plain",
         "Content-Length" => s.bytesize.to_s
       }, [s]]
    else
      return [404, {"Content-Type" => "text/plain"}, ["File not found\n"]]
    end
  end
  def send_data(data, content_type)
    [200,{"Content-Type" => content_type},[data]]
  end
  
  # helpers
  def url_for(prms)
    @req.route.url_for(prms, req.host, req.port, req.scheme)
  end
  def link_to(title,prms)
    return tags.a(prms,title) if prms.is_a?(String)
    raw(@req.route.link_to(title,prms, req.host, req.port, req.scheme))
  end
  def raw(text)
    NonEscapeString.new(text)
  end
  def escape_html(s)
    tags.escape_html(s)
  end
  def tags
    HTMLTagBuilder
  end
  def table_by_array(header,content,opts={})
    TableHelper.table_by_array(header,content,opts)
  end
  def form(data={},param_name = nil, opts = {})
    FormHelper.new(data,param_name,opts)
  end
  def file_form(data={},param_name = nil, opts = {})
    FormHelper.new(data,param_name,opts.merge(:enctype => 'multipart/form-data'))
  end
  def errorlog(severity, text)
    logid = Egalite::ErrorLogger.write(:severity => severity, :ipaddress => @req.ipaddr, :text => text, :url => @req.url)
    logid
  end

  # From WEBrick.
  MIME_TYPES = {
    "ai"    => "application/postscript",
    "asc"   => "text/plain",
    "avi"   => "video/x-msvideo",
    "bin"   => "application/octet-stream",
    "bmp"   => "image/bmp",
    "class" => "application/octet-stream",
    "cer"   => "application/pkix-cert",
    "crl"   => "application/pkix-crl",
    "crt"   => "application/x-x509-ca-cert",
   #"crl"   => "application/x-pkcs7-crl",
    "css"   => "text/css",
    "dms"   => "application/octet-stream",
    "doc"   => "application/msword",
    "dvi"   => "application/x-dvi",
    "eps"   => "application/postscript",
    "etx"   => "text/x-setext",
    "exe"   => "application/octet-stream",
    "gif"   => "image/gif",
    "htm"   => "text/html",
    "html"  => "text/html",
    "jpe"   => "image/jpeg",
    "jpeg"  => "image/jpeg",
    "jpg"   => "image/jpeg",
    "js"    => "text/javascript",
    "lha"   => "application/octet-stream",
    "lzh"   => "application/octet-stream",
    "mov"   => "video/quicktime",
    "mpe"   => "video/mpeg",
    "mpeg"  => "video/mpeg",
    "mpg"   => "video/mpeg",
    "pbm"   => "image/x-portable-bitmap",
    "pdf"   => "application/pdf",
    "pgm"   => "image/x-portable-graymap",
    "png"   => "image/png",
    "pnm"   => "image/x-portable-anymap",
    "ppm"   => "image/x-portable-pixmap",
    "ppt"   => "application/vnd.ms-powerpoint",
    "ps"    => "application/postscript",
    "qt"    => "video/quicktime",
    "ras"   => "image/x-cmu-raster",
    "rb"    => "text/plain",
    "rd"    => "text/plain",
    "rtf"   => "application/rtf",
    "sgm"   => "text/sgml",
    "sgml"  => "text/sgml",
    "tif"   => "image/tiff",
    "tiff"  => "image/tiff",
    "txt"   => "text/plain",
    "xbm"   => "image/x-xbitmap",
    "xls"   => "application/vnd.ms-excel",
    "xml"   => "text/xml",
    "xpm"   => "image/x-xpixmap",
    "xwd"   => "image/x-xwindowdump",
    "zip"   => "application/zip",
  }
end

module CSRFFilter
  module ClassMethods
    def protect_from_csrf(except: [])
      exempt_actions = Array(except).map(&:to_s).freeze
      define_method(:csrf_check_required?) { |action| !exempt_actions.include?(action) }
    end
  end

  def self.included(controller)
    controller.extend(ClassMethods)
  end

  def csrf_check_required?(_action)
    false
  end

  # Keep the token helper out of the public action namespace.
  private def csrf_token
    CSRFFilter.token_for(session)
  end

  private def valid_csrf_request?
    CSRFFilter.valid_request?(req, req.action_method)
  end

  def self.token_for(session)
    key = session&.sstr
    OpenSSL::HMAC.hexdigest('SHA256', key, 'egalite.csrf.v1') if key && !key.empty?
  end

  def self.valid_request?(req, action)
    request = req.rack_request
    if %w[GET HEAD OPTIONS].include?(request.request_method)
      return !action.to_s.match?(/(?:\A|_)(?:post|put|patch|delete)\z/i)
    end

    origin = request.get_header('HTTP_ORIGIN')
    return false if origin && origin != request.base_url
    return false if request.get_header('HTTP_SEC_FETCH_SITE') == 'cross-site'

    expected = token_for(req.session)
    return false unless expected
    supplied = request.get_header('HTTP_X_CSRF_TOKEN') || request.POST['csrf']
    supplied.is_a?(String) && Rack::Utils.secure_compare(expected, supplied)
  end

  def after_filter_return_value(response)
    response = super
    token = csrf_token
    return response unless token

    if response.is_a?(Hash)
      response.merge(:csrf => token)
    elsif defined?(Sequel::Model) && response.is_a?(Sequel::Model)
      response[:csrf] = token
      response
    else
      response
    end
  end
end

class CSRFController < Controller
  include CSRFFilter
end

class EgaliteError < RuntimeError
end
class EgaliteResponse
  attr_accessor :command
  attr_accessor :param
  
  def initialize(com, param = nil)
    @command = com
    @param = param
  end
end

class Environment
  attr_reader :db, :opts

  def initialize(db,opts)
    @db = db
    @opts = opts
  end
end

class Request
  class CookieJar < Hash
    def initialize(received)
      super()
      replace(received)
      @received = received.transform_values(&:dup)
      @written = {}
    end

    def initialize_copy(original)
      super
      @written = @written.dup
    end

    def []=(name, value)
      super.tap { @written[name] = true }
    end
    alias store []=

    def merge!(*others, &block)
      hashes = others.map { |other| Hash.try_convert(other) || other }
      super(*hashes, &block).tap do
        hashes.each { |other| other.each_key { |name| @written[name] = true } }
      end
    end
    alias update merge!

    def replace(other)
      super.tap { @written = keys.to_h { |name| [name, true] } }
    end

    def for_response
      # An explicit assignment can refresh a cookie even if its value is unchanged.
      select { |name, value| @written.key?(name) || !@received.key?(name) || @received[name] != value }
    end
  end
  private_constant :CookieJar

  attr_accessor :session, :cookies, :authorization
  attr_accessor :language, :method
  attr_accessor :route, :controller, :action, :params, :path_info, :path_params
  attr_accessor :controller_class, :action_method, :inner_path
  attr_reader :rack_request, :time, :handler

  def initialize(values = {})
    @rack_request = values[:rack_request]
    @cookies = CookieJar.new(@rack_request ? @rack_request.cookies : {})
    @handler = values[:handler]
    @rack_env = values[:rack_env]
    @time = Time.now
  end

  def cookies_for_response
    @cookies.is_a?(CookieJar) ? @cookies.for_response : @cookies
  end

  def accept_language
    @rack_env['HTTP_ACCEPT_LANGUAGE']
  end
  def scheme
    @rack_request.scheme
  end
  def port
    @rack_request.port
  end
  def host
    @rack_request.host
  end
  def ipaddr
    @rack_request.ip
  end
  def path
    @rack_request.path
  end
  def url
    @rack_request.url
  end
  def referrer
    @rack_request.referrer
  end
end

class Handler
  attr_reader :template_engine
  attr_accessor :routes
  
  def initialize(opts = {})
    @routes = opts[:routes] || Route.default_routes
    
    db = opts[:db]
    @db = db
    @opts = opts
    @head_handler = Rack::Head.new(Rack::ContentLength.new(method(:handle_request)))
    @env = Environment.new(db, opts)
    opts[:static_root] ||= "static/"

    @template_path = opts[:template_path] || 'pages/'
    @template_path << '/' if @template_path[-1..-1] != '/'
    @template_engine = opts[:template_engine] || HTMLTemplate
    
    @profile_logger = opts[:profile_logger]
    @notfound_template = opts[:notfound_template]
    if opts[:error_template_file]
      @error_template = File.read(opts[:error_template_file])
    else
      @error_template = opts[:error_template]
    end
    @admin_emails = opts[:admin_emails]
    @email_from = opts[:email_from]
    @exception_log_table = opts[:exception_log_table]
    if @exception_log_table
      Egalite::ErrorLogger.table = db[@exception_log_table]
      Egalite::ErrorLogger.admin_emails = @admin_emails
      Egalite::ErrorLogger.email_from = @email_from
    end
  end

 private
  def load_template(tmpl)
    # to expand: template caching
    if File.file?(tmpl) && File.readable?(tmpl)
      File.read(tmpl)
    else
      nil
    end
  end

  def escape_html(s)
    Rack::Utils.escape_html(s)
  end
  
  def display_notfound
    if @notfound_template
      [404, {"Content-Type" => "text/html"}, [load_template(@notfound_template)]]
    else
      [404, {"Content-Type" => "text/plain"}, ['404 not found']]
    end
  end
  def redirect(url)
    url = url.gsub(/\r/, "%0D").gsub(/\n/, "%0A")
    [302,{'Location' => url}, [url]]
  end
  def get_controller(controllername,action, method)
    # HTTPメソッドと一致するアクション名は却下する(メソッド名で受け付けるべき)
      # /controller/get みたいな名前でgetがパスパラメータとして渡るべき
      # といいつつ後方互換性を考慮してとりあえずget/post/headだけ却下
    return nil if %w[get post head].include?(action&.downcase)
    
    action = method if action.blank?
    action = action.downcase
    action.gsub!(/[^0-9a-z_]/,'')
    
    return nil if action == ""
    Controller.new.methods.each { |s| return nil if action.downcase == s.to_s }
    
    controllername ||= ''
    controllername = controllername.split('/').map { |c|
      c.downcase!
      # 英数字以外が含まれるものはコントローラーとはみなさない。
      return nil if c =~ /[^0-9a-z]/
      c.capitalize
    }.join
    controllername = 'Default' if controllername.blank?
    
    kontroller = Object.const_get(controllername+'Controller') rescue nil
    return nil unless kontroller.is_a?(Class) && kontroller < Controller
    
    controller = kontroller.new
    method = method.downcase
    
    suffix = action[/_(get|head|post|put|patch|delete|options)\z/, 1]
    return nil if suffix && suffix != method

    unless controller.respond_to?(action)
      if controller.respond_to?("#{action}_#{method}")
        action = "#{action}_#{method}"
      else
        return nil
      end
    end
    [controller, action]
  end
  
  def forbidden
    [403, {'Content-Type' => 'text/plain'}, ['Forbidden']]
  end
  
  def display_internal_server_error(e)
    html = [
    "<html><body>",
    "<h1>Internal server error.</h1>"
    ]
    if defined?(ShowException) && ShowException
      html += [
        "<p>Exception: #{escape_html(e.to_s)}</p>",
        "<h2>Back trace</h2>",
        "<p>#{e.backtrace.map{|s|escape_html(s)}.join("<br/>\n")}</p>"
      ]
    end
    html << "</body></html>"
    [500, {'content-type' => 'text/html'}, [html.join("\n")]]
  end
  
  def set_cookies_to_response(headers, cookies)
    cookie_opts = @opts[:cookie_opts] || {}
    cookies.each do |name, value|
      unless value.is_a?(Hash)
        value = {
          :value => value.to_s,
          :expires => Time.now + (cookie_opts[:expire_after] || 3600),
          :path => cookie_opts[:path] || '/',
          :secure => cookie_opts[:secure] || false
        }
      end
      Rack::Utils.set_cookie_header!(headers, Rack::Utils.escape(name), value)
    end
  end
  
 public
  def inner_dispatch(req, values)
    # recursive controller call to handle include tag or delegate.
    stringified = StringifyHash.create(values)
    (path, params) = req.route.get_path_and_params_from_params(stringified)
    newreq = req.clone
    newreq.params = params
    method = 'GET'
    method = values[:http_method] if values[:http_method]
    dispatch(path, params, method, newreq)
  end
  def run_controller(controller, action, req)
    # invoke controller
    controller.env = @env
    controller.req = req
    controller.params = req.params
    if controller.is_a?(CSRFFilter)
      req.rack_request.set_header('egalite.csrf_protected', true)
      if controller.csrf_check_required?(action) && !CSRFFilter.valid_request?(req, action)
        return forbidden
      end
    end
    
    before_filter_result = controller.before_filter
    if before_filter_result != true
      return before_filter_result if before_filter_result.is_a?(Array)
      return [200,{'Content-Type' => "text/html"},[before_filter_result]] if before_filter_result.is_a?(String)
      return forbidden unless before_filter_result.respond_to?(:command)
      response = case before_filter_result.command
       when :delegate
        inner_dispatch(req, before_filter_result.param)
       when :redirect
        redirect(before_filter_result.param)
       when :notfound
        display_notfound
       else
        forbidden
      end
      return response
    end
    
    nargs = controller.method(action).arity
    args = req.path_params[0,nargs.abs] || []
    if nargs > 0
      args.size.upto(nargs-1) { args << nil }
    end
    raise SecurityError unless controller.respond_to?(action, false)

    s = Time.now
    values = controller.send(action,*args)
    t = Time.now - s
    @profile_logger.puts "#{Time.now}: ctrl #{t}sec #{controller.class.name}.#{action} (#{req.path_info})" if @profile_logger
    
    values = controller.after_filter_return_value(values)
    
    # result handling
    result = if values.respond_to?(:command)
      case values.command
       when :delegate
        inner_dispatch(req, values.param)
       when :redirect
        redirect(values.param)
       when :notfound
        display_notfound
      end
    elsif values.is_a?(Array)
      values
    elsif values.is_a?(String)
      html = controller.after_filter_html(values)
      [200,{'Content-Type' => "text/html"},[html]]
    elsif values.is_a?(Rack::Response)
      values.to_a
    elsif values == nil
      raise "egalite error: controller returned nil as a response."
    else
      htmlfile = controller.template_file
      unless htmlfile
        htmlfile = [req.controller,req.action].compact.join('_')
        htmlfile = 'index' if htmlfile.blank?
        htmlfile += '.html'
      end
      html = load_template(@template_path + htmlfile)
      return [404, {"Content-Type" => "text/plain"}, ["Template not found: #{htmlfile}\n"]] unless html
      
      # apply on_html_load filter
      html = controller.filter_on_html_load(html, htmlfile)
      
      s = Time.now
      if File.extname(htmlfile) == '.ehtml'
        html = EHTMLTemplate.new(htmlfile, controller: controller).render(html, values)
      else
        template = @template_engine.new
        template.controller = controller
        template.handleTemplate(html, values) { |options| inner_dispatch(req, options)[2].join("") }
      end
      t = Time.now - s
      
      html = controller.after_filter_html(html)
      
      @profile_logger.puts "#{Time.now}: view #{t}sec #{controller.class.name}.#{action} (#{req.path_info})" if @profile_logger

      [200,{"Content-Type"=>"text/html"},[html]]
    end
    return result
  end
  
  def dispatch(path, params, method, req, first_call = false)
    # routing
    (controller_name, action_name, path_params, prmhash) = nil
    (controller, action) = nil
    
    routing_methods = first_call && method == 'HEAD' ? [method, 'GET'] : [method]
    route = nil
    routing_methods.each do |routing_method|
      @routes.each do |definition|
        candidate = definition.clone(freeze: false)
        puts "Routing: matching: #{candidate.inspect}" if defined?(RouteDebug) && RouteDebug
        route_result = candidate.match(path)
        next unless route_result

        (controller_name, action_name, path_params, prmhash) = route_result
        puts "Routing: pre-matched: #{route_result.inspect}" if defined?(RouteDebug) && RouteDebug
        (controller, action) = get_controller(controller_name, action_name, routing_method)
        if controller
          route = candidate
          break
        end
      end
      break if route
    end
    return display_notfound unless controller

    puts "Routing: matched: #{controller.class} #{action}" if defined?(RouteDebug) && RouteDebug
    params = prmhash.merge(params)
    
    req.route = route
    req.controller = controller_name
    req.controller_class = controller
    req.action = action_name
    req.action_method = action
    req.inner_path = path
    req.path_params = path_params
    req.path_info = path_params.join('/')

    res = run_controller(controller, action, req)
    
    if first_call
      res = res.to_a.dup
      headers = Rack::Headers[res[1]]
      if (cookies = headers['set-cookie']).is_a?(Array)
        headers['set-cookie'] = cookies.dup
      end
      set_cookies_to_response(headers, req.cookies_for_response)
      res[1] = headers
      controller.after_filter(res)
      
      # access log
      elapsed_seconds = format('%.6f', Time.now - req.time)
      log = [req.time.iso8601, req.ipaddr, elapsed_seconds, req.url, req.referrer]
      log += controller.log_values.to_a
      line = log.map {|s| s.to_s.delete("\t\r\n")}.join("\t")
      AccessLogger.write(line)
    end
    res
  end

private
  def stringify_hash(params)
    sh = StringifyHash.new
    params.each { |k,v|
      if v.is_a?(Hash)
        sh[k] = stringify_hash(v)
      else
        sh[k] = v
      end
    }
    sh
  end
public

  def call(rack_env)
    if rack_env[Rack::REQUEST_METHOD] == Rack::HEAD
      response = @head_handler.call(rack_env)
      # Leave the length unknown for streams instead of letting outer middleware infer zero.
      response[2] = [].each unless response[1].key?('content-length')
      response
    else
      handle_request(rack_env)
    end
  end

private
  def handle_request(rack_env)
    # set up logging
    
    res = nil

    req = Rack::Request.new(rack_env)
    
    begin
      ereq = Request.new(
        :rack_request => req,
        :rack_env => rack_env,
        :handler => self
      )
      req.set_header(Rack::RACK_REQUEST_COOKIE_HASH, ereq.cookies)

      # parameter handling
      params = stringify_hash(req.params)

      puts "before-cookie: #{ereq.cookies.inspect}" if @opts[:cookie_debug]
      
      ereq.params = params

      authorization_keys = ['HTTP_AUTHORIZATION', 'X-HTTP_AUTHORIZATION', 'X_HTTP_AUTHORIZATION']
      key = authorization_keys.detect { |key| rack_env.has_key?(key) }
      ereq.authorization = rack_env[key] if key
      
      if @opts[:session_handler]
        ereq.session = @opts[:session_handler].new(@env,ereq.cookies, @opts[:session_opts] || {})
        ereq.session.load
      end
      
      res = dispatch(req.path_info, params, req.request_method, ereq, true)
      status, headers, body = res.to_a
      headers = Rack::Headers[headers] unless headers.is_a?(Rack::Headers)
      body = [body] if body.is_a?(String)
      headers['cache-control'] ||= 'private, no-store' if rack_env['egalite.csrf_protected']

      puts "after-cookie: #{headers['set-cookie'].inspect}" if @opts[:cookie_debug]

      content_type = headers['content-type']
      if status == 200 && content_type =~ /text\/html/i && content_type !~ /charset/i
        headers['content-type'] = @opts[:charset] || 'text/html; charset=utf-8'
      end
      res = [status, headers, body]
      
     rescue StandardError, SecurityError => e
      raise e if $raise_exception
      
      begin
        # write error log
        logid = nil
        if @exception_log_table and not e.is_a?(UserError)
          logid = ErrorLogger.write_exception(e,{:ipaddress => req.ip, :url => req.url})
        end
        
        # show exception
        
        if @error_template
          values = {}
          values[:logid] = logid if logid
          values[:exception] = e.to_s
          values[:backtrace] = e.backtrace
          values[:message] = e.message if e.is_a?(UserError) or e.is_a?(SystemError)
          values[:usererror] = true if e.is_a?(UserError)
          html = @template_engine.new.handleTemplate(@error_template.dup,values)
          res = [500, {"content-type"=>"text/html; charset=utf-8"}, [html]]
        else
          res = display_internal_server_error(e)
        end
      rescue StandardError, SecurityError => e2
        res = display_internal_server_error(e2)
      end
    end
    
    res = res.to_a
    p res if @opts[:response_debug]
    res
  end
end

end # module end

class StaticController < Egalite::Controller
  def get
    raise SecurityError unless env.opts[:static_root]
    
    path = req.path_info
    path.gsub!(/[^0-9a-zA-Z\(\)\. \/_\-]/,'')
    if path.include?("..") or path =~ /^\//
      return [403, {"Content-Type" => "text/plain"}, ["Forbidden\n"]]
    end
    root = File.realpath(env.opts[:static_root])
    resolved = File.realpath(File.join(root, path))
    unless resolved == root || resolved.start_with?(File.join(root, ''))
      return [403, {"content-type" => "text/plain"}, ["Forbidden\n"]]
    end
    send_file(resolved, MIME_TYPES[File.extname(path).delete_prefix('.')] || "text/plain")
  rescue Errno::ENOENT, Errno::ENOTDIR, Errno::EACCES, Errno::ELOOP
    [404, {"content-type" => "text/plain"}, ["File not found\n"]]
  end
end
