# frozen_string_literal: true

require 'sinatra/base'
require 'json'
require 'sentry-ruby'

class ChatbotApp < Sinatra::Base
  configure do
    set :server, :puma
    set :port, 4567
    set :bind, '0.0.0.0'
  end

  RESPONSES = [
    "That's a great question! Let me think about that...",
    "I understand what you're saying. Here's my perspective...",
    'Interesting point! Have you considered looking at it this way?',
    "I'm processing your request. The answer might surprise you!",
    'Based on my analysis, I would suggest the following approach...',
    "That's something I've been thinking about too!",
    'Let me break this down for you step by step.',
    'Great question! The short answer is: it depends.',
    "I've analyzed your input and here's what I found...",
    "Thanks for asking! Here's what I know about that topic.",
    "Hmm, that's a tricky one. Let me give it my best shot.",
    "I appreciate your curiosity! Here's my response...",
    'After careful consideration, I believe the answer is...',
    'That reminds me of an interesting concept...',
    "You've raised a valid point. Here's my take on it."
  ].freeze

  AVAILABLE_TOOLS = [
    { name: 'get_weather', description: 'Get current weather for a location', parameters: { location: 'string' } },
    { name: 'search_web', description: 'Search the web for information', parameters: { query: 'string' } },
    { name: 'calculate', description: 'Perform mathematical calculations', parameters: { expression: 'string' } }
  ].freeze

  MODELS = ['gpt-4o', 'gpt-4o-mini', 'claude-3-sonnet', 'claude-3-haiku'].freeze

  MIN_DELAY_MS = 100
  MAX_DELAY_MS = 500

  helpers do
    def random_delay
      delay_ms = rand(MIN_DELAY_MS..MAX_DELAY_MS)
      sleep(delay_ms / 1000.0)
      delay_ms
    end

    def random_response
      RESPONSES.sample
    end

    def random_model
      MODELS.sample
    end

    def random_token_count(base, variance)
      base + rand(-variance..variance)
    end

    def json_response(data, status_code = 200)
      content_type :json
      status status_code
      data.to_json
    end

    def generate_tool_output(tool_name)
      case tool_name
      when 'get_weather'
        { temperature: rand(50..85), conditions: %w[sunny cloudy rainy].sample }
      when 'search_web'
        { results: ['Result 1', 'Result 2', 'Result 3'], count: 3 }
      when 'calculate'
        { result: rand(1..1000) }
      else
        { status: 'completed' }
      end
    end

    # Simulate tool execution with proper Sentry span
    def execute_tool(tool_name, tool_input)
      Sentry.with_child_span(op: 'gen_ai.execute_tool', description: "execute_tool #{tool_name}") do |span|
        if span
          span.set_data('gen_ai.operation.name', 'execute_tool')
          span.set_data('gen_ai.tool.name', tool_name)

          tool_def = AVAILABLE_TOOLS.find { |t| t[:name] == tool_name }
          span.set_data('gen_ai.tool.description', tool_def[:description]) if tool_def
          span.set_data('gen_ai.tool.type', 'function')
          span.set_data('gen_ai.tool.input', tool_input.to_json)
        end

        # Simulate tool execution delay
        sleep(rand(50..150) / 1000.0)

        # Generate fake tool output
        output = generate_tool_output(tool_name)

        span&.set_data('gen_ai.tool.output', output.to_json)

        output
      end
    end

    # Simulate LLM chat completion with proper Sentry span
    def llm_chat_completion(messages, model, system)
      Sentry.with_child_span(op: 'gen_ai.chat', description: "chat #{model}") do |span|
        input_tokens = random_token_count(150, 50)
        output_tokens = random_token_count(80, 30)

        if span
          # Required common attributes
          span.set_data('gen_ai.operation.name', 'chat')
          span.set_data('gen_ai.request.model', model)
          span.set_data('gen_ai.response.model', model)
          span.set_data('gen_ai.system', system)

          # Request data
          span.set_data('gen_ai.request.messages', messages.to_json)
          span.set_data('gen_ai.request.available_tools', AVAILABLE_TOOLS.to_json)
          span.set_data('gen_ai.request.max_tokens', 1024)
          span.set_data('gen_ai.request.temperature', 0.7)
          span.set_data('gen_ai.request.top_p', 0.9)
        end

        # Simulate LLM processing delay
        random_delay

        response_text = random_response
        tool_calls = nil

        # 30% chance to simulate a tool call
        if rand < 0.3
          tool = AVAILABLE_TOOLS.sample
          tool_input = case tool[:name]
                       when 'get_weather' then { location: 'San Francisco' }
                       when 'search_web' then { query: 'latest AI news' }
                       when 'calculate' then { expression: '42 * 17' }
                       end

          tool_calls = [{ name: tool[:name], type: 'function_call', arguments: tool_input.to_json }]

          # Execute the tool (this creates a child span)
          tool_output = execute_tool(tool[:name], tool_input)
          response_text = "Based on #{tool[:name]}: #{tool_output.to_json}. #{response_text}"

          # Add tokens for tool interaction
          input_tokens += random_token_count(50, 20)
          output_tokens += random_token_count(30, 10)
        end

        if span
          # Response data
          span.set_data('gen_ai.response.text', response_text)
          span.set_data('gen_ai.response.tool_calls', tool_calls.to_json) if tool_calls

          # Token usage data
          span.set_data('gen_ai.usage.input_tokens', input_tokens)
          span.set_data('gen_ai.usage.output_tokens', output_tokens)
          span.set_data('gen_ai.usage.total_tokens', input_tokens + output_tokens)
        end

        { text: response_text, input_tokens: input_tokens, output_tokens: output_tokens }
      end
    end

    # Invoke the AI agent with proper Sentry span
    def invoke_agent(agent_name, user_message)
      model = random_model
      system = model.start_with?('gpt') ? 'openai' : 'anthropic'

      # Build messages for LLM
      messages = [
        { role: 'system', content: "You are #{agent_name}, a helpful AI assistant." },
        { role: 'user', content: user_message }
      ]

      Sentry.with_child_span(op: 'gen_ai.invoke_agent', description: "invoke_agent #{agent_name}") do |span|
        if span
          # Required common attributes
          span.set_data('gen_ai.operation.name', 'invoke_agent')
          span.set_data('gen_ai.agent.name', agent_name)
          span.set_data('gen_ai.request.model', model)
          span.set_data('gen_ai.system', system)

          # Request data
          span.set_data('gen_ai.request.messages', messages.to_json)
          span.set_data('gen_ai.request.available_tools', AVAILABLE_TOOLS.to_json)
          span.set_data('gen_ai.request.temperature', 0.7)
        end

        # Call the LLM (this creates a child span)
        result = llm_chat_completion(messages, model, system)

        if span
          # Response data
          span.set_data('gen_ai.response.text', result[:text])
          span.set_data('gen_ai.response.model', model)

          # Token usage (aggregate)
          span.set_data('gen_ai.usage.input_tokens', result[:input_tokens])
          span.set_data('gen_ai.usage.output_tokens', result[:output_tokens])
          span.set_data('gen_ai.usage.total_tokens', result[:input_tokens] + result[:output_tokens])
        end

        result
      end
    end

    # Process chat request
    def process_chat(user_message, agent_name)
      start_time = Time.now

      # Get or create a transaction
      transaction = Sentry.get_current_scope.get_transaction

      if transaction.nil?
        # Create our own transaction if none exists
        transaction = Sentry.start_transaction(op: 'http.server', name: 'POST /chat')
        Sentry.get_current_scope.set_span(transaction)
        own_transaction = true
      end

      # Invoke the AI agent (this creates all the GenAI spans)
      result = invoke_agent(agent_name, user_message)

      processing_time_ms = ((Time.now - start_time) * 1000).to_i

      # Finish our own transaction if we created it
      transaction.finish if own_transaction

      {
        response: result[:text],
        processing_time_ms: processing_time_ms,
        timestamp: Time.now.iso8601,
        echo: user_message,
        usage: {
          input_tokens: result[:input_tokens],
          output_tokens: result[:output_tokens],
          total_tokens: result[:input_tokens] + result[:output_tokens]
        }
      }
    end
  end

  before do
    content_type :json
  end

  # Health check endpoint
  get '/health' do
    json_response({ status: 'ok', timestamp: Time.now.iso8601 })
  end

  # Chat endpoint - POST /chat
  post '/chat' do
    request_body = JSON.parse(request.body.read)
    user_message = request_body['message']
    agent_name = request_body['agent'] || 'Chatbot Assistant'

    return json_response({ error: 'Message is required' }, 400) if user_message.nil? || user_message.strip.empty?

    result = process_chat(user_message, agent_name)
    json_response(result)
  rescue JSON::ParserError
    json_response({ error: 'Invalid JSON in request body' }, 400)
  end

  # Chat endpoint - GET /chat (for simple testing)
  get '/chat' do
    message = params['message']
    agent_name = params['agent'] || 'Chatbot Assistant'

    return json_response({ error: 'Message query parameter is required' }, 400) if message.nil? || message.strip.empty?

    result = process_chat(message, agent_name)
    json_response(result)
  end

  # List available endpoints
  get '/' do
    json_response({
                    name: 'Ruby Chatbot API',
                    version: '1.0.0',
                    endpoints: {
                      'GET /' => 'This help message',
                      'GET /health' => 'Health check',
                      'POST /chat' => 'Send a chat message (body: {"message": "your message", "agent": "optional agent name"})',
                      'GET /chat?message=your+message&agent=AgentName' => 'Send a chat message via query param'
                    }
                  })
  end

  # Test error endpoint
  get '/error' do
    raise 'Test Sentry error!'
  end

  # Handle 404
  not_found do
    json_response({ error: 'Endpoint not found' }, 404)
  end
end

# Run the app directly if this file is executed
ChatbotApp.run! if __FILE__ == $PROGRAM_NAME
