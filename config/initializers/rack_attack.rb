class Rack::Attack
  throttle("limit_ai_requests_per_ip", limit: 3, period: 1.day) do |req|
    if req.path.start_with?("/ask")
      req.ip
    end
  end

  self.throttled_response = lambda do |_env|
    [
      429,
      { "Content-Type" => "application/json" },
      [{ error: "Daily limit reached. Please try again tomorrow." }.to_json]
    ]
  end
end
