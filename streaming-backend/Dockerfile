FROM php:8.4-fpm

# Set working directory inside container
WORKDIR /var/www

# Install core system dependencies
RUN apt-get update && apt-get install -y \
    build-essential \
    libpng-dev \
    libjpeg62-turbo-dev \
    libfreetype6-dev \
    locales \
    zip \
    jpegoptim optipng pngquant gifsicle \
    vim \
    unzip \
    git \
    curl \
    libzip-dev \
    libonig-dev

# Clear out apt cache memory 
RUN apt-get clean && rm -rf /var/list/apt/lists/*

# Install native Laravel PHP extensions
RUN docker-php-ext-install pdo_mysql mbstring zip exif pcntl
RUN docker-php-ext-configure gd --with-freetype --with-jpeg
RUN docker-php-ext-install gd

# Install Composer inside container environment
COPY --from=composer:latest /usr/bin/composer /usr/bin/composer

# Expose port 9000 for web interface communication
EXPOSE 9000
CMD ["php-fpm"]