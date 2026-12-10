FROM python:3.13-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY pico_proxy/ pico_proxy/

CMD ["uvicorn", "pico_proxy.main:app", "--host", "0.0.0.0", "--port", "8000"]
