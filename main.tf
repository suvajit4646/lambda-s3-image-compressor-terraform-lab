# Bucket creation source & destination
resource "aws_s3_bucket" "source_bucket" {
  bucket = "my-image-source-bucket-4646"
force_destroy = true
}
resource "aws_s3_bucket" "dest_bucket" {
  bucket = "my-image-dest-bucket-4646"
force_destroy = true
}
# Public access block for buckets
resource "aws_s3_bucket_public_access_block" "source_private" {
  bucket = aws_s3_bucket.source_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_public_access_block" "dest_private" {
  bucket = aws_s3_bucket.dest_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_iam_role" "lambda_exec_role" {
  name = "image_compression_lambda_role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}
resource "aws_iam_role_policy" "lambda_s3_policy" {
  name = "lambda_s3_compression_policy"
  role = aws_iam_role.lambda_exec_role.id

  # Terraform's "jsonencode" function converts a
  # Terraform expression result to valid JSON syntax.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "s3:GetObject",
        ]
        Effect   = "Allow"
        Resource = "${aws_s3_bucket.source_bucket.arn}/*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = aws_s3_bucket.source_bucket.arn
      },
       {
        Action = [
          "s3:PutObject",
        ]
        Effect   = "Allow"
        Resource = "${aws_s3_bucket.dest_bucket.arn}/*"
      },
      {
        Effect   = "Allow"
        Action   = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}
resource "aws_lambda_function" "image_compressor" {
  filename      = "lambda_payload.zip"
  function_name = "ImageCompressor"
  role          = aws_iam_role.lambda_exec_role.arn
  handler       = "lambda_function.lambda_handler"
  #code_sha256   = data.archive_file.example.output_base64sha256
  timeout          = 30
  memory_size      = 256
  runtime = "python3.12"
  layers = ["arn:aws:lambda:us-east-1:770693421928:layer:Klayers-p312-Pillow:7"]

  environment {
    variables = {
     DEST_BUCKET = aws_s3_bucket.dest_bucket.bucket
    }
  }
}
resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowExecutionFromS3Bucket"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.image_compressor.arn
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.source_bucket.arn
}
resource "aws_s3_bucket_notification" "bucket_notification" {
  bucket = aws_s3_bucket.source_bucket.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.image_compressor.arn
    events              = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_lambda_permission.allow_s3]
}