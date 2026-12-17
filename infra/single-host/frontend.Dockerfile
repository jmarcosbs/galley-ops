# syntax=docker/dockerfile:1
FROM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
# Selective copies exclude local env files, Git data and old builds from the image.
COPY next.config.mjs postcss.config.mjs tailwind.config.ts tsconfig.json ./
COPY public ./public
COPY src ./src
ARG NEXT_PUBLIC_API_BASE_URL
ARG NEXT_PUBLIC_WS_BASE_URL
ARG NEXT_PUBLIC_BRAND_NAME
ARG NEXT_PUBLIC_BRAND_SHORT_NAME
ARG NEXT_PUBLIC_BRAND_DESCRIPTOR
ARG NEXT_PUBLIC_BRAND_BADGE_LABEL
ARG NEXT_PUBLIC_BRAND_CATEGORY_LABEL
ARG NEXT_PUBLIC_BRAND_TAGLINE
ARG NEXT_PUBLIC_PWA_NAME
ARG NEXT_PUBLIC_PWA_SHORT_NAME
ARG NEXT_PUBLIC_PWA_DESCRIPTION
ENV NEXT_PUBLIC_API_BASE_URL=$NEXT_PUBLIC_API_BASE_URL \
    NEXT_PUBLIC_WS_BASE_URL=$NEXT_PUBLIC_WS_BASE_URL \
    NEXT_TELEMETRY_DISABLED=1
RUN npm run build

FROM nginx:stable-alpine
COPY --from=build /app/out /usr/share/nginx/html
