# frozen_string_literal: true

require_relative "base"

module PageObjects
  module Sections
    class Course < PageObjects::Sections::Base
      element :name, ".name"
      element :name_link, ".name a"
      element :view_in_publish, ".view-in-publish a"
    end
  end
end
