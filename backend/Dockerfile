FROM python:3.11

WORKDIR /app
COPY . .

RUN pip install fastapi uvicorn \
    && useradd -r -u 10001 appuser
USER appuser

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]

