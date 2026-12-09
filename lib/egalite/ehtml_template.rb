require 'rexml/document'
require 'rack/utils'

module Egalite
  # A small, XML-based HTML view. Parse application templates only; values are
  # supplied separately and are never parsed as template instructions.
  class EHTMLTemplate
    class Error < StandardError; end

    ELEMENTS = %w[html head title body main nav section header footer div span h1 h2 h3
                  p ul ol li a strong em b i br form label input button].freeze
    VOID = %w[br input].freeze
    ATTRIBUTES = {
      'a' => %w[href], 'form' => %w[action method],
      'label' => %w[for], 'input' => %w[type name value placeholder required],
      'button' => %w[type name value]
    }.freeze
    GLOBAL_ATTRIBUTES = %w[id class title lang].freeze
    PATH = /\A[a-zA-Z_]\w*(?:\.[a-zA-Z_]\w*)*\z/
    BINDING = /(\{\{.*?\}\})/m

    def initialize(filename, controller: nil)
      @filename = filename
      @csrf = CSRFFilter.token_for(controller.session) if controller.is_a?(CSRFFilter)
    end

    def render(source, values)
      raise Error, "#{@filename}: XML declarations and DTDs are unsupported" if source.match?(/<\?|<!DOCTYPE/i)

      # A bare &=key; is not XML. Carry its spelling through the XML parser
      # so both notations are evaluated only after the output context is known.
      xml = source.gsub(HTMLTemplate::RE_PLACE) { "{{=#{Rack::Utils.escape_html(Regexp.last_match(1))}}}" }
      root = REXML::Document.new(xml).root
      raise Error, "#{@filename}: expected a root element" unless root
      fail_at(root, 'pass a Hash of view values') unless values.is_a?(Hash)
      html = render_element(root, [values])
      root.expanded_name == 'html' ? "<!doctype html>\n#{html}" : html
    rescue REXML::ParseException => error
      reason = error.continued_exception&.message || error.message.lines.first.chomp
      raise Error, "#{@filename}:#{error.line}: #{reason}"
    end

    private

    def fail_at(node, message)
      raise Error, "#{@filename} (#{node.xpath}): #{message}"
    end

    def lookup(path, scopes, node, legacy: false)
      if legacy
        keys = path.start_with?('.') ? path.split('.').reject(&:empty?) : [path]
        return scopes.first if keys.empty?
      else
        fail_at(node, "invalid binding #{path.inspect}; use a dotted hash key") unless PATH.match?(path)
        keys = path.split('.')
      end
      value = scopes.find { |scope| scope.key?(keys.first) || scope.key?(keys.first.to_sym) }
      keys.each do |key|
        unless value.is_a?(Hash) && (value.key?(key) || value.key?(key.to_sym))
          return nil if legacy
          fail_at(node, "missing view value: #{path}")
        end
        value = value.key?(key) ? value[key] : value[key.to_sym]
      end
      value
    end

    def interpolate(text, scopes, node, body: false)
      text.split(BINDING).map do |part|
        if part.start_with?('{{') && part.end_with?('}}')
          expression = part[2...-2].strip
          value = if expression.start_with?('=')
            lookup(expression.delete_prefix('='), scopes, node, legacy: true)
          else
            lookup(expression, scopes, node)
          end
          if value.is_a?(NonEscapeString)
            fail_at(node, 'HTML fragments are only valid in body text') unless body
            next value
          end
          part = value.to_s
        elsif part.include?('{{') || part.include?('}}')
          fail_at(node, 'unbalanced {{ }} binding')
        end
        body ? Rack::Utils.escape_html(part) : part
      end.join
    end

    def children(node, scopes)
      node.children.map do |child|
        case child
        when REXML::Element then render_element(child, scopes)
        when REXML::Comment then ''
        when REXML::Text then interpolate(child.value, scopes, node, body: true)
        else fail_at(node, 'unsupported XML node')
        end
      end.join
    end

    def render_element(node, scopes)
      name = node.expanded_name
      return render_control(node, scopes) if %w[group if unless].include?(name)

      fail_at(node, "unsupported element #{name}") unless ELEMENTS.include?(name)
      attributes = render_attributes(node, scopes)
      if VOID.include?(name)
        fail_at(node, "#{name} must be empty") unless node.children.empty?
        return "<#{name}#{attributes}>"
      end
      content = if name == 'title'
        fail_at(node, 'title expects text') unless node.children.all? { |child| child.is_a?(REXML::Text) }
        Rack::Utils.escape_html(interpolate(node.texts.map(&:value).join, scopes, node))
      else
        children(node, scopes)
      end
      if name == 'form' && node.attributes['method'].to_s.casecmp?('post') && @csrf
        content = "<input type=\"hidden\" name=\"csrf\" value=\"#{Rack::Utils.escape_html(@csrf)}\">" + content
      end
      "<#{name}#{attributes}>#{content}</#{name}>"
    end

    def render_control(node, scopes)
      name = node.name
      fail_at(node, 'use a single name attribute') unless node.attributes.keys == ['name']
      value = lookup(node.attributes['name'], scopes, node)
      if name == 'group'
        fail_at(node, 'group expects an array of hashes') unless value.is_a?(Array)
        return value.map do |row|
          fail_at(node, 'group expects a hash for each row') unless row.is_a?(Hash)
          children(node, [row, *scopes])
        end.join
      end
      visible = name == 'if' ? !value.blank? : value.blank?
      visible ? children(node, scopes) : ''
    end

    def render_attributes(node, scopes)
      node.attributes.map do |name, source|
        allowed = GLOBAL_ATTRIBUTES.include?(name) || ATTRIBUTES.fetch(node.name, []).include?(name)
        fail_at(node, "unsupported attribute #{name}") unless allowed
        if %w[method type name required].include?(name) && source.include?('{{')
          fail_at(node, "#{name} must be literal")
        end
        value = interpolate(source, scopes, node)
        if %w[href action].include?(name)
          unless value.start_with?('/') && !value.start_with?('//') && !value.match?(/[\\\x00-\x20\x7f]/)
            fail_at(node, "#{name} expects a local path starting with one /")
          end
        elsif name == 'method' && !%w[get post].include?(value.downcase)
          fail_at(node, 'form method must be get or post')
        end
        " #{name}=\"#{Rack::Utils.escape_html(value)}\""
      end.join
    end
  end
end
