class ApplicationServiceResult < Data.define(:data, :error, :metadata)
  def self.success(data: nil, metadata: {})
    new(data:, error: nil, metadata: metadata.freeze)
  end

  def self.failure(error:, data: nil, metadata: {})
    new(data:, error:, metadata: metadata.freeze)
  end

  def success?
    error.nil?
  end

  def failure?
    !success?
  end
end
