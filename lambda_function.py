import boto3
import os
import uuid
import urllib.parse
from PIL import Image

s3_client = boto3.client('s3')
DEST_BUCKET = os.environ['DEST_BUCKET']

def lambda_handler(event, context):
    for record in event['Records']:
        source_bucket = record['s3']['bucket']['name']
        
        # 1. URL-decode the S3 object key (handles spaces and special characters)
        raw_key = record['s3']['object']['key']
        key = urllib.parse.unquote_plus(raw_key)
        
        # 2. Define a clean filename and temporary local download path
        file_name = os.path.basename(key)
        download_path = f'/tmp/{uuid.uuid4()}-{file_name}'
        
        # 3. Download the original image from the source bucket
        s3_client.download_file(source_bucket, key, download_path)
        
        # 4. Define the 4 compression levels: (max_width, max_height, quality)
        compressions = {
            'high': (800, 800, 50),     # Max 800x800, 50% quality
            'medium': (1200, 1200, 70), # Max 1200x1200, 70% quality
            'low': (1920, 1920, 90),    # Max 1920x1920, 90% quality
            'thumbnail': (200, 200, 60) # Max 200x200, 60% quality
        }
        
        # 5. Process and resize the image
        with Image.open(download_path) as image:
            # Convert images with alpha channel or palette mode (e.g. PNGs) to RGB
            if image.mode in ("RGBA", "P"):
                image = image.convert("RGB")
                
            for label, (width, height, quality) in compressions.items():
                img_copy = image.copy()
                img_copy.thumbnail((width, height))
                
                # Save compressed image locally in /tmp/
                upload_path = f'/tmp/{label}-{file_name}'
                img_copy.save(upload_path, 'JPEG', quality=quality)
                
                # Upload to destination bucket under subfolders (e.g. high/image.jpg)
                dest_key = f"{label}/{file_name}"
                s3_client.upload_file(upload_path, DEST_BUCKET, dest_key)
                
    return {
        'statusCode': 200,
        'body': '4 compressed images successfully created and uploaded.'
    }