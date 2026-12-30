#!/bin/bash
# Script outline to install and build kernel.
# Author: Siddhant Jajoo.

set -e
set -u

OUTDIR=/tmp/aeld
KERNEL_REPO=git://git.kernel.org/pub/scm/linux/kernel/git/stable/linux-stable.git
KERNEL_VERSION="v6.18.64"
BUSYBOX_VERSION=1_33_1
FINDER_APP_DIR=$(realpath $(dirname $0))
ARCH=arm64
CROSS_COMPILE=aarch64-none-linux-gnu-

if [ $# -lt 1 ]
then
	echo "Using default directory ${OUTDIR} for output"
else
	OUTDIR=$1
	echo "Using passed directory ${OUTDIR} for output"
fi

mkdir -p ${OUTDIR}

cd "$OUTDIR"
if [ ! -d "${OUTDIR}/linux-stable" ]; then
    #Clone only if the repository does not exist.
	echo "CLONING GIT LINUX STABLE VERSION ${KERNEL_VERSION} IN ${OUTDIR}"
	git clone ${KERNEL_REPO} --depth 1 --single-branch --branch ${KERNEL_VERSION}
fi
if [ ! -e ${OUTDIR}/linux-stable/arch/${ARCH}/boot/Image ]; then
    cd linux-stable
    echo "Checking out version ${KERNEL_VERSION}"
    git checkout -f ${KERNEL_VERSION}

    # TODO: Add your kernel build steps here
	# Deep clean the kernel build tree
	echo "Deep clean the kernel build tree"
	make -j10 ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- mrproper
	# Configure for our virt arm dev board to be simulated in QEMU
	echo "Configure for our virt arm dev board to be simulated in QEMU"
	make -j10 ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- defconfig
	# Build a kernel image for booting with QEMU
	echo "Build a kernel image for booting with QEMU"
	make -j10 ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- all
	# Build any kernel modules
	echo "Build any kernel modules"
	make -j10 ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- modules
	# Build the devicetree
	echo "Build the devicetree"
	make -j10 ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- dtbs
fi

echo "Adding the Image in outdir"
sudo cp ${OUTDIR}/linux-stable/arch/${ARCH}/boot/Image ${OUTDIR}/
echo "Creating the staging directory for the root filesystem"
cd "$OUTDIR"
if [ -d "${OUTDIR}/rootfs" ]
then
	echo "Deleting rootfs directory at ${OUTDIR}/rootfs and starting over"
    sudo rm  -rf ${OUTDIR}/rootfs
fi

# Create rootfs
mkdir rootfs
cd rootfs

# TODO: Create necessary base directories
mkdir -p bin dev etc home lib lib64 proc sbin sys tmp usr var
mkdir -p usr/bin usr/lib usr/sbin
mkdir -p var/log

cd "$OUTDIR"
if [ ! -d "${OUTDIR}/busybox" ]
then
git clone git://busybox.net/busybox.git
    cd busybox
    git checkout ${BUSYBOX_VERSION}
    # TODO:  Configure busybox
	
else
    cd busybox
fi
echo "THIS IS MY PATH: $PATH"
# TODO: Make and install busybox
echo "THIS IS DISTCLEAN" 
make distclean
echo "THIS IS DEFCONFIG"
make defconfig
echo "THIS IS make"
make -j8 ARCH=${ARCH} CROSS_COMPILE=${CROSS_COMPILE}
echo "THIS IS MAKE INSTALL"
make CONFIG_PREFIX=${OUTDIR}/rootfs ARCH=${ARCH} CROSS_COMPILE=${CROSS_COMPILE} install

#Current working directory will be $OUTDIR/busybox, so we need to navigate out back to the rootfs
cd $OUTDIR/rootfs
echo "Library dependencies"
${CROSS_COMPILE}readelf -a bin/busybox | grep "program interpreter"
${CROSS_COMPILE}readelf -a bin/busybox | grep "Shared library"

# TODO: Add library dependencies to rootfs
cd $FINDER_APP_DIR
pwd
cp -r ../library-dependencies/ld-linux-aarch64.so.1 ${OUTDIR}/rootfs/lib/
cp -r ../library-dependencies/libm.so.6 ${OUTDIR}/rootfs/lib64/
cp -r ../library-dependencies/libresolv.so.2 ${OUTDIR}/rootfs/lib64/
cp -r ../library-dependencies/libc.so.6 ${OUTDIR}/rootfs/lib64/

# TODO: Make device nodes
cd $OUTDIR/rootfs
# Make the null device
sudo mknod -m 666 dev/null c 1 3
# Make the console device
sudo mknod -m 600 dev/console c 5 1 

# TODO: Clean and build the writer utility
cd ${FINDER_APP_DIR}
make clean
make CROSS_COMPILE=aarch64-none-linux-gnu- writer
cp writer ${OUTDIR}/rootfs/home/

# TODO: Copy the finder related scripts and executables to the /home directory
# on the target rootfs
cp finder.sh ${OUTDIR}/rootfs/home
mkdir -p ${OUTDIR}/rootfs/home/conf/
cp conf/assignment.txt ${OUTDIR}/rootfs/home/conf/
cp conf/username.txt ${OUTDIR}/rootfs/home/conf/
cp finder-test.sh ${OUTDIR}/rootfs/home
cp autorun-qemu.sh ${OUTDIR}/rootfs/home

# TODO: Chown the root directory
cd ${OUTDIR}/rootfs/
sudo chown -R root:root * 

# TODO: Create initramfs.cpio.gz
echo "Creating initframfs.cpio.gz"
cd "$OUTDIR/rootfs"
echo "RUNNING FIND"
find . | cpio -H newc -ov --owner root:root > ${OUTDIR}/initramfs.cpio
echo "RUNNING GZIP"
cd $OUTDIR
gzip -f initramfs.cpio
