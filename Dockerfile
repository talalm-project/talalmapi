FROM ruby:4.1-slim
WORKDIR /app
ENV BUNDLE_PATH=/usr/local/bundle LANG=C.UTF-8
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential libpq-dev libyaml-dev pkg-config git curl postgresql-client \
    latexmk texlive-latex-extra texlive-xetex texlive-luatex fonts-lmodern \
    && rm -rf /var/lib/apt/lists/*
COPY Gemfile Gemfile.lock ./
RUN bundle install --jobs 4
RUN useradd --create-home rails && chown rails:rails /app
COPY --chown=rails:rails . .
USER rails
EXPOSE 3000
CMD ["bundle", "exec", "rails", "server", "-b", "0.0.0.0"]
