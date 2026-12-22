# Web tier for Kubernetes: Nginx with the static site baked in.
# Build from the repository root:  docker build -f nginx/Dockerfile -t devops-demo-web:ci .
FROM nginx:1.27-alpine
COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY frontend /usr/share/nginx/html
