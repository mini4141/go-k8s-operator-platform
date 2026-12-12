package server

import (
	"bytes"
	"context"
	"fmt"
	"os"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/service/s3"
)

// S3Exporter writes to a bucket. On EKS the credentials come from IRSA (the pod's
// service account role); locally S3_ENDPOINT points at the S3 stand-in.
type S3Exporter struct {
	Bucket string
	client *s3.Client
}

// NewS3Exporter reads AWS_REGION, EXPORT_BUCKET and the optional S3_ENDPOINT.
func NewS3Exporter(ctx context.Context) (*S3Exporter, error) {
	cfg, err := config.LoadDefaultConfig(ctx)
	if err != nil {
		return nil, err
	}
	endpoint := os.Getenv("S3_ENDPOINT")
	c := s3.NewFromConfig(cfg, func(o *s3.Options) {
		if endpoint != "" {
			o.BaseEndpoint = aws.String(endpoint)
			o.UsePathStyle = true
		}
	})
	bucket := os.Getenv("EXPORT_BUCKET")
	if bucket == "" {
		return nil, fmt.Errorf("EXPORT_BUCKET is not set")
	}
	if endpoint != "" { // the stand-in starts empty
		_, _ = c.CreateBucket(ctx, &s3.CreateBucketInput{Bucket: aws.String(bucket)})
	}
	return &S3Exporter{Bucket: bucket, client: c}, nil
}

// Put uploads the body as JSON.
func (e *S3Exporter) Put(ctx context.Context, key string, body []byte) (string, error) {
	_, err := e.client.PutObject(ctx, &s3.PutObjectInput{
		Bucket: aws.String(e.Bucket), Key: aws.String(key), Body: bytes.NewReader(body), ContentType: aws.String("application/json"),
	})
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("s3://%s/%s", e.Bucket, key), nil
}
