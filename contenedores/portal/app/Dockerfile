FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
RUN useradd -r -u 10001 portal
USER portal
EXPOSE 8000
CMD ["gunicorn", "--preload", "-w", "3", "-b", "0.0.0.0:8000", "--access-logfile", "-", "app:app"]
