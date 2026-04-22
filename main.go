/*
Copyright 2024 IBM Corporation

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

Author: simon.ai@ibm.com
*/

package main

import (
	"context"
	"fmt"
	"net"
	"os"
	"os/signal"
	"syscall"

	"github.com/spf13/pflag"
	"google.golang.org/grpc"
	"k8s.io/klog/v2"
	runtimeapi "k8s.io/cri-api/pkg/apis/runtime/v1"
)

const (
	defaultSocketPath = "/var/run/fusion-hub.sock"
	version           = "1.0.0"
)

var (
	socketPath = pflag.String("socket-path", defaultSocketPath, "Path to the CRI socket")
	logLevel   = pflag.Int("v", 2, "Log level")
)

// FusionHubService implements the CRI RuntimeService and ImageService
type FusionHubService struct {
	runtimeapi.UnimplementedRuntimeServiceServer
	runtimeapi.UnimplementedImageServiceServer
}

// Version returns the runtime name, version, and API version
func (s *FusionHubService) Version(ctx context.Context, req *runtimeapi.VersionRequest) (*runtimeapi.VersionResponse, error) {
	return &runtimeapi.VersionResponse{
		Version:           version,
		RuntimeName:       "fusion-hub",
		RuntimeVersion:    version,
		RuntimeApiVersion: "v1",
	}, nil
}

// Status returns the status of the runtime
func (s *FusionHubService) Status(ctx context.Context, req *runtimeapi.StatusRequest) (*runtimeapi.StatusResponse, error) {
	return &runtimeapi.StatusResponse{
		Status: &runtimeapi.RuntimeStatus{
			Conditions: []*runtimeapi.RuntimeCondition{
				{
					Type:   "RuntimeReady",
					Status: true,
				},
				{
					Type:   "NetworkReady",
					Status: true,
				},
			},
		},
	}, nil
}

func main() {
	pflag.Parse()
	
	// Initialize klog
	klog.InitFlags(nil)
	klog.Infof("IBM Fusion Hub CRI Runtime v%s starting...", version)
	klog.Infof("Socket path: %s", *socketPath)

	// Remove existing socket if it exists
	if err := os.RemoveAll(*socketPath); err != nil {
		klog.Fatalf("Failed to remove existing socket: %v", err)
	}

	// Create Unix socket listener
	listener, err := net.Listen("unix", *socketPath)
	if err != nil {
		klog.Fatalf("Failed to listen on socket %s: %v", *socketPath, err)
	}
	defer listener.Close()

	// Set socket permissions
	if err := os.Chmod(*socketPath, 0660); err != nil {
		klog.Warningf("Failed to set socket permissions: %v", err)
	}

	// Create gRPC server
	server := grpc.NewServer()
	service := &FusionHubService{}
	
	// Register CRI services
	runtimeapi.RegisterRuntimeServiceServer(server, service)
	runtimeapi.RegisterImageServiceServer(server, service)

	// Handle shutdown signals
	sigChan := make(chan os.Signal, 1)
	signal.Notify(sigChan, syscall.SIGINT, syscall.SIGTERM)
	
	go func() {
		sig := <-sigChan
		klog.Infof("Received signal %v, shutting down...", sig)
		server.GracefulStop()
	}()

	klog.Info("IBM Fusion Hub CRI Runtime is ready")
	fmt.Printf("Listening on %s\n", *socketPath)
	
	// Start serving
	if err := server.Serve(listener); err != nil {
		klog.Fatalf("Failed to serve: %v", err)
	}

	klog.Info("IBM Fusion Hub CRI Runtime stopped")
}

// Made with Bob
