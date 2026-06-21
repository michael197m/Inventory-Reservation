require "rails_helper"

RSpec.describe ApplicationServiceResult do
  describe ".success" do
    it "creates a successful result" do
      result = described_class.success

      expect(result).to be_success
      expect(result).not_to be_failure
      expect(result.error).to be_nil
    end

    it "supports data" do
      data = Object.new

      expect(described_class.success(data:).data).to equal(data)
    end

    it "supports metadata" do
      metadata = { created: true }

      expect(described_class.success(metadata:).metadata).to eq(metadata)
    end
  end

  describe ".failure" do
    it "creates a failed result" do
      result = described_class.failure(error: "something_went_wrong")

      expect(result).not_to be_success
      expect(result).to be_failure
      expect(result.error).to eq("something_went_wrong")
    end

    it "supports data and metadata" do
      result = described_class.failure(
        error: "partial_failure",
        data: 2,
        metadata: { errors: [ "invalid_state" ] }
      )

      expect(result.data).to eq(2)
      expect(result.metadata).to eq(errors: [ "invalid_state" ])
    end
  end
end
