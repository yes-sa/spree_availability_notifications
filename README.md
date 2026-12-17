# Spree Availability notifications

This is a Availability notifications extension for [Spree Commerce](https://spreecommerce.org), an open source e-commerce platform built with Ruby on Rails.

## Installation

1. Add this extension to your Gemfile with this line:

    ```ruby
    bundle add spree_availability_notifications
    ```

2. Run the install generator

    ```ruby
    bundle exec rails g spree_availability_notifications:install
    ```

3. Restart your server

Spree 6.1+ only (Store API v3, Admin API, Liquid e-mails). See `docs/SPREE6.md` for the design and
`docs/SPREE6-HOST.md` for what the host app and the Next.js storefront have to do.

## Developing

1. Create a dummy app

    ```bash
    bundle update
    DB=postgres NO_MIGRATE=1 bundle exec rake test_app
    # point spec/dummy/config/database.yml at your test database, then
    RAILS_ENV=test bundle exec rake -f spec/dummy/Rakefile db:create db:migrate
    ```

2. Add your new code
3. Run tests

    ```bash
    bundle exec rspec
    ```

When testing your applications integration with this extension you may use it's factories.
Simply add this require statement to your spec_helper:

```ruby
require 'spree_availability_notifications/factories'
```

## Releasing a new version

```shell
bundle exec gem bump -p -t
bundle exec gem release
```

For more options please see [gem-release README](https://github.com/svenfuchs/gem-release)

## Contributing

If you'd like to contribute, please take a look at the
[instructions](CONTRIBUTING.md) for installing dependencies and crafting a good
pull request.
