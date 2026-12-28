FROM alpine:3.25
RUN apk update && apk upgrade --no-cache
COPY src/ /app/
WORKDIR /app
CMD ["sleep", "infinity"]
