# frozen_string_literal: true

require "rails_helper"

RSpec.describe Publish::ReturnToSupport do
  subject(:controller) { test_class.new }

  let(:test_class) do
    Class.new do
      def self.helper_method(*); end

      include Publish::ReturnToSupport

      attr_accessor :params, :current_user

      def support_completion_path(state)
        [:support_path, state]
      end

      def publish_completion_path
        :publish_path
      end

      # Stands in for ActionController's url_from. The real host check is
      # covered by spec/requests/publish/users_spec.rb.
      def url_from(location)
        location if location.to_s.start_with?("/") && !location.to_s.start_with?("//")
      end
    end
  end

  let(:admin) { instance_double(User, admin?: true) }
  let(:non_admin) { instance_double(User, admin?: false) }

  def parameters(hash)
    ActionController::Parameters.new(hash)
  end

  describe "#support_return_params and #completion_path" do
    context "when an admin requests return_to=support" do
      before do
        controller.current_user = admin
        controller.params = parameters(
          return_to: "support",
          support_return: { page: "3", sort: "last_signed_in" },
        )
      end

      it "returns support_return_params and passes state to support_completion_path" do
        state = { page: "3", sort: "last_signed_in" }

        expect(controller.send(:support_return_params)).to eq(
          return_to: "support",
          support_return: state,
        )
        expect(controller.send(:completion_path)).to eq(
          controller.send(:support_completion_path, state),
        )
      end
    end

    context "when nobody is signed in" do
      before do
        controller.current_user = nil
        controller.params = parameters(return_to: "support")
      end

      it "returns no support_return_params and uses the Publish path" do
        expect(controller.send(:support_return_params)).to eq({})
        expect(controller.send(:completion_path)).to eq(:publish_path)
      end
    end

    context "when the user is not an admin" do
      before do
        controller.current_user = non_admin
        controller.params = parameters(
          return_to: "support",
          support_return: { page: "3" },
        )
      end

      it "returns no support_return_params and uses the Publish path" do
        expect(controller.send(:support_return_params)).to eq({})
        expect(controller.send(:completion_path)).to eq(:publish_path)
      end
    end

    context "when return_to is absent" do
      before do
        controller.current_user = admin
        controller.params = parameters(support_return: { page: "3" })
      end

      it "returns no support_return_params and uses the Publish path" do
        expect(controller.send(:support_return_params)).to eq({})
        expect(controller.send(:completion_path)).to eq(:publish_path)
      end
    end
  end

  describe "#support_return_state" do
    before do
      controller.current_user = admin
    end

    it "passes through an unknown flat key" do
      controller.params = parameters(
        return_to: "support",
        support_return: { page: "2", unexpected: "keep-me" },
      )

      expect(controller.send(:support_return_state)).to eq(
        page: "2",
        unexpected: "keep-me",
      )
      expect(controller.send(:support_return_params)[:support_return]).to include(
        unexpected: "keep-me",
      )
    end

    it "drops nested hashes, arrays and blank values" do
      controller.params = parameters(
        return_to: "support",
        support_return: {
          page: "2",
          nested: { a: "1" },
          tags: %w[x y],
          blank: "",
          spaced: "  ",
        },
      )

      expect(controller.send(:support_return_state)).to eq(page: "2")
    end

    it "gives empty state when support_return is not a hash" do
      controller.params = parameters(
        return_to: "support",
        support_return: "not-a-hash",
      )

      expect(controller.send(:support_return_state)).to eq({})
      expect(controller.send(:support_return_params)).to eq(return_to: "support")
    end
  end

  describe "#back_path" do
    let(:back_to) { "/support/2026/providers/1/users/2" }

    it "uses back_to when an admin returns to Support" do
      controller.current_user = admin
      controller.params = parameters(
        return_to: "support",
        support_return: { back_to:, page: "3" },
      )

      expect(controller.send(:back_path)).to eq(back_to)
    end

    it "uses the completion path when there is no back_to" do
      controller.current_user = admin
      controller.params = parameters(return_to: "support", support_return: { page: "3" })

      expect(controller.send(:back_path)).to eq([:support_path, { page: "3" }])
    end

    it "uses the completion path when back_to is not a local path" do
      controller.current_user = admin
      controller.params = parameters(
        return_to: "support",
        support_return: { back_to: "https://evil.example/phish" },
      )

      expect(controller.send(:back_path)).to eq([:support_path, {}])
    end

    it "ignores back_to when the user is not an admin" do
      controller.current_user = non_admin
      controller.params = parameters(return_to: "support", support_return: { back_to: })

      expect(controller.send(:back_path)).to eq(:publish_path)
    end
  end

  describe "back_to and completion" do
    before do
      controller.current_user = admin
      controller.params = parameters(
        return_to: "support",
        support_return: { back_to: "/support/2026/providers/1/users/2", page: "3" },
      )
    end

    it "passes back_to on to the next step" do
      expect(controller.send(:support_return_params)[:support_return]).to include(
        back_to: "/support/2026/providers/1/users/2",
      )
    end

    it "does not pass back_to to support_completion_path" do
      expect(controller.send(:completion_path)).to eq([:support_path, { page: "3" }])
    end
  end

  describe "a controller without the path methods" do
    let(:test_class) do
      Class.new do
        def self.helper_method(*); end

        def self.name = "WidgetsController"

        include Publish::ReturnToSupport

        attr_accessor :params, :current_user
      end
    end

    it "names the missing method" do
      controller.current_user = non_admin
      controller.params = parameters({})

      expect { controller.send(:completion_path) }.to raise_error(
        NotImplementedError,
        /WidgetsController .* does not define publish_completion_path/,
      )
    end
  end

  describe "controllers that include it" do
    it "define every path method the concern calls" do
      Rails.application.eager_load!

      controllers = ActionController::Base.descendants.select { |klass| klass.include?(described_class) }
      missing = controllers.flat_map do |klass|
        described_class::REQUIRED_PATH_METHODS
          .reject { |name| klass.private_method_defined?(name) || klass.method_defined?(name) }
          .map { |name| "#{klass.name}##{name}" }
      end

      expect(controllers).not_to be_empty
      expect(missing).to be_empty
    end
  end
end
